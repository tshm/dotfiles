# OCI Always Free: Ampere A1 VM

**Scope:** current Oracle documentation reviewed 2026-09-14. This note does not provision anything.

## Decision for `oci-always-free`

The observed `oci-always-free` compartment is empty: no Compute instance, VCN, block volume, bucket, OKE cluster, database, load balancer, or reserved public IP was found. The A1 shape is exposed in Tokyo, and a point-in-time capacity report returned `AVAILABLE` for **1 OCPU / 6 GB**. It **can** hold an Always Free `VM.Standard.A1.Flex` instance if the tenancy is eligible and IAM permits the launch and network use. These observations do **not** prove tenancy-wide free-quota eligibility or reserve host capacity. OCI policies are an implicit deny and a launch needs Compute plus network permissions. [Oracle IAM policy model](https://docs.oracle.com/en-us/iaas/Content/Identity/Concepts/policies.htm) · [Capacity-report CLI](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/compute/compute-capacity-report/create.html)

## Documented Always Free entitlement

Oracle's current **Always Free Resources** page documents the first **1,500 OCPU-hours** and **9,000 GB-hours per month** for `VM.Standard.A1.Flex`, equivalent for an Always Free tenancy to **2 OCPUs and 12 GB memory total**. They are flexible resources: use them in one VM, or up to two 1-OCPU VMs. This is a tenancy total, not a per-compartment or per-VM allowance. [Always Free Compute](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm#compute)

| Allocation | A1 total | Storage from the same allowance | Use case |
| --- | --- | --- | --- |
| One VM | `2 OCPU`, `12 GB` | Default 50-GB boot volume | One larger Arm workload |
| Two VMs | `1 OCPU`, `6 GB` each | Two default 50-GB boot volumes | Split services; still `2 OCPU`, `12 GB` total |

The account has **200 GB total combined boot and block volume storage** and **five total volume backups**, both in the home region. A default boot volume is 50 GB; this allowance is shared with other Always Free boot/block volumes. [Always Free Block Volume](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm#blockvolume)

**Boot-volume wording conflict.** The same Always Free page calls the minimum boot volume 47 GB in its compute-allocation section, but its detailed block-volume section calls the minimum and default 50 GB. Plan storage using the documented 50-GB default rather than treating a 47-GB boot disk as guaranteed. [Always Free Resources](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)

> **Documentation conflict — do not plan on 4 OCPUs / 24 GB.** The older Arm reference says the first **3,000 OCPU-hours** and **18,000 GB-hours/month** are free for A1, whereas the newer Always Free page explicitly gives **1,500 / 9,000** and the post-trial rule below explicitly caps Always Free at **2 OCPUs / 12 GB**. Treat the dedicated, newer Always Free page and the Console's **Always Free-eligible** label as the operational limit until Oracle resolves the discrepancy. [Arm reference](https://docs.oracle.com/en-us/iaas/Content/Compute/References/arm.htm#start-for-free) · [Always Free Compute](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm#compute)

## Minimal recommended launch configuration

Use one `VM.Standard.A1.Flex` at **1 OCPU / 6 GB**, the default **50-GB boot volume**, and an Oracle Linux **aarch64** platform image. This leaves half of the documented A1 entitlement for a second small VM or later resize. No VCN currently exists in the compartment, so launching also requires a VCN and subnet. Assign a public IPv4 only if direct inbound access is required. This is a configuration recommendation, not a capacity reservation or a guarantee of free service.

The Always Free A1 image choices are Oracle Linux Cloud Developer, Oracle Linux, and Ubuntu; Cloud Developer requires at least 8 GB. For Arm, Oracle's platform-image reference identifies `aarch64` image names as Arm and images without it as x86; Ubuntu must be the regular image rather than Minimal Ubuntu. Windows images are not supported for Arm shapes. [Always Free A1 images](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm#compute) · [Platform images](https://docs.oracle.com/en-us/iaas/Content/Compute/References/images.htm) · [Compute shapes](https://docs.oracle.com/en-us/iaas/Content/Compute/References/computeshapes.htm#flexible)

## Constraints and gotchas

- **Home region only.** Always Free compute and block volumes must be created in the tenancy home region. The observed Tokyo home region therefore satisfies this location condition; a subscribed non-home region does not. Oracle excludes US Government Cloud regions from Free Tier. [Free Tier](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier.htm) · [Always Free resources](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)
- **Capacity is not an entitlement.** `Out of host capacity` means a temporary lack of Always Free shapes in the home region. Try another availability domain (where applicable) or wait; Oracle does not guarantee A1 host capacity. General Compute guidance also says not to specify a fault domain so OCI can choose one. [Always Free capacity guidance](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm#compute) · [Out of host capacity](https://docs.oracle.com/en-us/iaas/Content/Compute/Tasks/troubleshooting-out-of-host-capacity.htm)
- **Idle reclamation.** Oracle may reclaim an idle Always Free instance. For A1, idle means that over seven days CPU 95th-percentile, network utilization, and memory utilization are each below 20%. The criteria describe when Oracle may reclaim; they do not promise that any particular workload will be retained. [Idle Compute Instances](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm#compute)
- **Trial is separate from Always Free.** The Free Trial is US$300 for up to 30 days. Trial-created paid resources can be reclaimed when the trial ends. If A1 usage exceeds the Always Free total at trial end, Oracle disables all existing A1 instances and deletes them after 30 days unless the account is upgraded. [Free Tier lifecycle](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier.htm)
- **Upgrade is not a free-capacity guarantee.** Pay As You Go has no commitment; Always Free resources remain free after upgrade, but usage over the Always Free limits and non-Always-Free resources are billable. Upgrade may provide access to more Compute types, but Oracle does not promise A1 capacity. [Free Tier lifecycle](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier.htm) · [Free Tier FAQ](https://www.oracle.com/cloud/free/faq/)
- **Public networking.** A public IPv4 requires a public subnet, a public IP, internet gateway, routes, and security rules. The Always Free page does not require a public IP for every VM. Oracle's current VCN pricing page provides 10 TB/month public-internet egress free, but this note makes **no claim that a public IPv4 itself is an Always Free allowance**; verify the applicable OCI rate card before assigning one. [Public IP requirements](https://docs.oracle.com/en-us/iaas/Content/Network/Tasks/managingpublicIPs.htm) · [VCN pricing](https://www.oracle.com/cloud/networking/virtual-cloud-network/pricing/)

## Non-provisioning OCI CLI checks

These commands inspect metadata/limits or request a capacity **report**; none launches an instance, creates a volume, VCN, or public IP. They still require configured OCI CLI credentials and IAM permission. Replace placeholders; run them in the observed Tokyo home region.

```bash
# Does this compartment expose the A1 shape in this availability domain?
oci compute shape list \
  --compartment-id "$COMPARTMENT_OCID" \
  --availability-domain "$AD" \
  --shape VM.Standard.A1.Flex

# Available amount and selected-compartment usage for the A1 OCPU and memory limits.
# A 404 means that this limit does not support this availability API, not zero capacity.
oci limits resource-availability get \
  --compartment-id "$COMPARTMENT_OCID" \
  --service-name compute \
  --limit-name standard-a1-core-count \
  --availability-domain "$AD"
oci limits resource-availability get \
  --compartment-id "$COMPARTMENT_OCID" \
  --service-name compute \
  --limit-name standard-a1-memory-count \
  --availability-domain "$AD"

# Host-capacity report for the recommended 1-OCPU/6-GB VM.
# The report command requires the root (tenancy) compartment OCID.
oci compute compute-capacity-report create \
  --compartment-id "$TENANCY_OCID" \
  --availability-domain "$AD" \
  --shape-availabilities '[{"instanceShape":"VM.Standard.A1.Flex","instanceShapeConfig":{"ocpus":1,"memoryInGBs":6}}]'
```

`shape list` lists shapes that can launch in the supplied compartment (and can be image-filtered). `resource-availability get` returns usage and available amount only for supported limits. The capacity report is the appropriate pre-launch host-capacity check, but its answer is point-in-time and **does not reserve capacity**. [Shape-list CLI](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/compute/shape/list.html) · [Limits CLI](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/limits/resource-availability/get.html) · [Capacity-report CLI](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/compute/compute-capacity-report/create.html)
