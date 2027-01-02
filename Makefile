# initial setup
ISNIXOS:=$(shell grep ID=nixos /etc/os-release)
NIX:=$(shell which nix)
ISWSL:=$(shell uname -a | grep WSL)
PRIVATE_FLAKE:=$(wildcard $(HOME)/.dotfiles-private)
NIXOS_FLAKE:=$(if $(PRIVATE_FLAKE),$(PRIVATE_FLAKE),.)
NIXOS_FLAKE_ARGS:=$(if $(PRIVATE_FLAKE),--override-input dotfiles path:$(CURDIR))

HAS_CACHIX:=$(shell which cachix)
ifdef HAS_CACHIX
CACHIX:=cachix watch-exec tshmcache --
else
CACHIX:=
endif
NIXOS_CACHIX:=$(if $(PRIVATE_FLAKE),,$(CACHIX))

ifndef NONH
HAS_NH:=$(shell which nh)
endif

home-manager: nix
ifdef HAS_NH
	NIX_CONFIG="warn-dirty = false" ${CACHIX} nh home switch --backup-extension backup
else
	NIX_CONFIG="warn-dirty = false" ${CACHIX} nix run home-manager/master -- switch --flake .
endif

APPSRC := $(shell find ./homes/apps/ -name '*.nix')
APPS := $(patsubst ./homes/apps/%.nix, update.%, $(APPSRC))
# Resolve credentials in the recipe shell, never in Make's command output.
github_token = $${GH_TOKEN:-$${GITHUB_TOKEN:-$$(gh auth token --hostname github.com 2>/dev/null || :)}}

xx:
	${NIXOS_CACHIX} nixos-rebuild build --flake ${NIXOS_FLAKE}${TARGET} ${NIXOS_FLAKE_ARGS}

apphash_update: $(APPS)

dev:
	$(MAKE) -C ./agent

update.%: ./homes/apps/%.nix
	@GH_TOKEN="$(github_token)" python3 ./scripts/update-app-hash.py "$<"

.PHONY: all clean dev home-manager hooks-update kanata nix nix-upgrade os resh sd-burn sudo up update xx .git/hooks/pre-commit
.PHONY: spi.img result-spi installer-iso migration-iso
.PHONY: vicinae-deps-update herdr-mods-update

.PHONY: check-config
check-config:
	@status=0; \
	compare() { \
		actual=$$(readlink -e "$$2" 2>/dev/null) || actual=; \
		if [ "$$actual" = "$$3" ]; then \
			printf '[OK] %s\n' "$$1"; \
		else \
			printf '[DIFF] %s\n  expected: %s\n  actual:   %s\n' \
				"$$1" "$$3" "$${actual:-<missing>}"; \
			status=1; \
		fi; \
	}; \
	host=$$(hostname); \
	user=$$(id -un); \
	if [ -n "$(ISNIXOS)" ]; then \
		printf 'Evaluating NixOS (%s)...\n' "$$host"; \
		if expected=$$(nix eval --raw --no-write-lock-file \
			'$(NIXOS_FLAKE)#nixosConfigurations.'"\"$$host\""'.config.system.build.toplevel.outPath' \
			$(NIXOS_FLAKE_ARGS)); then \
			compare 'NixOS: running' /run/current-system "$$expected"; \
			compare 'NixOS: booted' /run/booted-system "$$expected"; \
			compare 'NixOS: next boot' /nix/var/nix/profiles/system "$$expected"; \
		else \
			printf '[ERROR] NixOS evaluation failed\n'; \
			status=1; \
		fi; \
	else \
		printf '[SKIP] NixOS: not a NixOS host\n'; \
	fi; \
	printf 'Evaluating Home Manager (%s@%s)...\n' "$$user" "$$host"; \
	if expected=$$(nix eval --raw --no-write-lock-file \
		'.#homeConfigurations.'"\"$$user@$$host\""'.activationPackage.outPath'); then \
		state=$${XDG_STATE_HOME:-$$HOME/.local/state}; \
		profile="$$state/nix/profiles/home-manager"; \
		legacy="/nix/var/nix/profiles/per-user/$$user/home-manager"; \
		if [ ! -L "$$profile" ] && [ -L "$$legacy" ]; then profile=$$legacy; fi; \
		active="$$state/home-manager/gcroots/current-home"; \
		legacy="$${XDG_CACHE_HOME:-$$HOME/.cache}/.gcroots/current-home"; \
		if [ ! -L "$$active" ] && [ -L "$$legacy" ]; then active=$$legacy; fi; \
		compare 'Home Manager: profile' "$$profile" "$$expected"; \
		compare 'Home Manager: activated' "$$active" "$$expected"; \
	else \
		printf '[ERROR] Home Manager evaluation failed\n'; \
		status=1; \
	fi; \
	exit "$$status"

migration-iso:
	nix build path:.#nixosConfigurations.migration-installer.config.system.build.isoImage --out-link result-migration-installer
up: update apphash_update hooks-update vicinae-deps-update herdr-mods-update

sd-burn: spi.img
	sudo dd if=spi.img of=${SD_DEV} bs=10MB oflag=dsync status=progress

spi.img: result-spi
	, unzstd result-spi/sd-image/*.img.zst -o spi.img
	echo , qemu-system-aarch64 -M raspi4b -drive file=spi.img,format=raw -nographic

result-spi: ./hosts/spi/default.nix
	@echo "Building spi host image on x86 Linux..."
	${CACHIX} nix build .#packages.aarch64-linux.spi-image --out-link result-spi

installer-iso:
	nix build .#nixosConfigurations.installer.config.system.build.isoImage --out-link result-installer

ifdef NIX
nix:; @echo nix exists
else
nix:
	@echo no nix
	curl --proto '=https' --tlsv1.2 -sSf \
		-L https://install.determinate.systems/nix | sh -s -- install

nix-upgrade:
	sudo determinate-nixd upgrade
endif

ifdef ISNIXOS
all: sudo home-manager os
else
all: home-manager
endif

sudo:; sudo echo sudo

os: sudo
ifdef HAS_NH
	${NIXOS_CACHIX} nh os boot ${NIXOS_FLAKE} ${NIXOS_FLAKE_ARGS}
else
	${NIXOS_CACHIX} sudo nixos-rebuild boot --flake ${NIXOS_FLAKE} ${NIXOS_FLAKE_ARGS}
endif

clean:
	which nh && nh clean all
	nix-collect-garbage -d
	nix-store --optimize

update:
	@token="$(github_token)"; \
	if [ -n "$$token" ]; then \
		export NIX_CONFIG="$$(printf '%s\nextra-access-tokens = github.com=%s' "$$NIX_CONFIG" "$$token")"; \
	fi; \
	nix flake update
	# cd ./homes/modules/node2nix; make
	cd k8s && devbox update --no-install

herdr-mods-update:
	@GH_TOKEN="$(github_token)" python3 herdr-app/update.py

vicinae-deps-update:
	npm --prefix x/vicinae/extensions/tailscale update --package-lock-only --ignore-scripts --no-audit --no-fund

nvim: ~/.local/bin/nvim ~/.config/nvim
~/.local/bin/nvim:
	mkdir -p ~/.local/bin/
	curl -LO https://github.com/neovim/neovim/releases/latest/download/nvim.appimage
	chmod u+x nvim.appimage
	mv nvim.appimage ~/.local/bin/nvim

resh:
	curl -fsSL https://raw.githubusercontent.com/curusarn/resh/master/scripts/rawinstall.sh | bash

ifdef ISWSL
.PHONY: herdr-app
herdr-app:
	python3 herdr-app/install.py --wsl

REPO:=jtroo/kanata
.PHONY: kanata
kanata:
	@V=$$(curl -s 'https://api.github.com/repos/${REPO}/releases/latest' | jq -r .tag_name) && \
		echo "latest release: $$V"; \
	# prefer a Windows x86/x64 zip: collect asset names and URLs then filter with grep/awk
	ASSETS=$$(curl -s 'https://api.github.com/repos/${REPO}/releases/latest' | jq -r '.assets[] | [.name, .browser_download_url] | @tsv'); \
	ZIPURL=$$(echo "$$ASSETS" | grep -iE 'win|windows' | grep -iE 'x86|x64|amd64|x86_64' | awk -F"\t" '{print $$2}' | head -n1); \
	if [ -z "$$ZIPURL" ]; then \
		ZIPURL=$$(echo "$$ASSETS" | grep -iE 'win|windows' | awk -F"\t" '{print $$2}' | head -n1); \
	fi; \
	if [ -z "$$ZIPURL" ]; then \
		ZIPURL=$$(echo "$$ASSETS" | awk -F"\t" '{print $$2}' | head -n1); \
	fi; \
	if [ -z "$$ZIPURL" ]; then echo "no .zip asset found for ${REPO} release $$V"; exit 1; fi; \
	mkdir -p kanata tmp tmp/extract; \
	wget -q -O tmp/kanata.zip "$$ZIPURL"; \
	unzip -o tmp/kanata.zip -d tmp/extract >/dev/null; \
	# ensure the zip had contents
	if [ -z "$$(find tmp/extract -mindepth 1 -print -quit)" ]; then echo "zip appears empty for ${REPO} release $$V"; exit 1; fi; \
	# copy all files from the zip into kanata/ (preserve structure)
	mkdir -p kanata; cp -a tmp/extract/. kanata/; \
	# remove ARM binaries and keep only x86/x64 windows executables
	find kanata -type f \( -iname '*arm*' -o -iname '*arm64*' \) -exec rm -f {} + || true; \
	# remove any .exe that doesn't look like x86/x64/amd64/win32
	find kanata -type f -iname '*.exe' \! \( -iname '*x64*' -o -iname '*x86*' -o -iname '*amd64*' -o -iname '*win32*' \) -exec rm -f {} + || true; \
	# ensure at least one .exe exists
	if [ -z "$$(find kanata -type f -iname '*.exe' -print -quit)" ]; then echo "no x86/x64 windows binaries found in zip"; exit 1; fi; \
	echo "kanata x86/x64 windows binaries copied into kanata/"

endif

hooks-update:
	pre-commit autoupdate

.git/hooks/pre-commit: flake.lock hooks-update
	pre-commit install -f
