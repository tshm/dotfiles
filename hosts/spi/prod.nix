{ user, ... }:

{
  fileSystems = {
    "/" = {
      device = "/dev/disk/by-label/NIXOS_SD";
      fsType = "ext4";
    };
    "/mnt/data" = {
      device = "/dev/sda1";
      fsType = "ext4";
      options = [ "defaults" "nofail" ];
    };
    "/mnt/nfs" = {
      device = "192.168.1.1:/share/nfs";
      fsType = "nfs";
      options = [ "defaults" "noauto" "nofail" ];
    };
  };

  services.cron = {
    enable = true;
    systemCronJobs = [
      "10 *     * * *   ${user}   . /etc/profile && /mnt/data/srv/duck.sh"
      "30 */2   * * *   ${user}   . /etc/profile && /mnt/data/yt/Video/dl.sh"
    ];
  };

  networking = {
    hostName = "spi";
    interfaces.eth0.useDHCP = true;

    # Match before Tailscale's INPUT jump so no other interface can reach the Webapp.
    firewall.extraCommands = ''
      iptables -C INPUT ! -i lo -p tcp --dport 9120 -j DROP 2>/dev/null ||
        iptables -I INPUT 1 ! -i lo -p tcp --dport 9120 -j DROP
      ip6tables -C INPUT ! -i lo -p tcp --dport 9120 -j DROP 2>/dev/null ||
        ip6tables -I INPUT 1 ! -i lo -p tcp --dport 9120 -j DROP
      iptables -C INPUT -i eth0 -s 192.168.1.0/24 -d 192.168.1.113 -p tcp --dport 9120 -j ACCEPT 2>/dev/null ||
        iptables -I INPUT 1 -i eth0 -s 192.168.1.0/24 -d 192.168.1.113 -p tcp --dport 9120 -j ACCEPT
      iptables -C INPUT -i tailscale0 -s 100.64.0.0/10 -d 100.69.100.55 -p tcp --dport 9120 -j ACCEPT 2>/dev/null ||
        iptables -I INPUT 1 -i tailscale0 -s 100.64.0.0/10 -d 100.69.100.55 -p tcp --dport 9120 -j ACCEPT
    '';
    firewall.extraStopCommands = ''
      iptables -D INPUT -i tailscale0 -s 100.64.0.0/10 -d 100.69.100.55 -p tcp --dport 9120 -j ACCEPT 2>/dev/null || true
      iptables -D INPUT -i eth0 -s 192.168.1.0/24 -d 192.168.1.113 -p tcp --dport 9120 -j ACCEPT 2>/dev/null || true
      iptables -D INPUT ! -i lo -p tcp --dport 9120 -j DROP 2>/dev/null || true
      ip6tables -D INPUT ! -i lo -p tcp --dport 9120 -j DROP 2>/dev/null || true
    '';

    # useNetworkd = false;
    # interfaces = {
    #   eth0 = {
    #     useDHCP = false;
    #     ipv4.addresses = [{
    #       address = "192.168.1.113";
    #       prefixLength = 24;
    #     }];
    #   };
    # };
    #
    # defaultGateway = {
    #   address = "192.168.1.1";
    #   interface = "eth0";
    # };
    # nameservers = [ "8.8.8.8" "1.1.1.1" ];

    wireless = {
      enable = true;
      networks = {
      };
    };
  };

  services.tailscale = {
    openFirewall = true;
    extraSetFlags = [ "--advertise-exit-node" "--accept-routes" ];
  };

  services.syncthing.enable = true;
  virtualisation.docker.enable = true;
}
