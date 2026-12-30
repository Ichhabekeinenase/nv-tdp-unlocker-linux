## Install

Run these from a clone of this repository.

1. List the GPUs. Note each GPU's index (as in `nvidia-smi`) and match it to its own payload.

   ```sh
   sudo ./nvbios system devices
   ```

2. Prepare a profile, with one `--device` per GPU (`--userspace manual` for the `.run` driver; `rpm`, `deb` or
   `pacman` for a package-manager driver). This step only writes the output directory.

   ```sh
   sudo ./nvbios system prepare \
     --device 0 /path/to/gpu0.bin \
     --device 1 /path/to/gpu1.bin \
     --driver-source /path/to/open-gpu-kernel-modules \
     --userspace manual --output "$PWD/gpu-profile"
   ```

   A device can also be selected by GPU UUID or PCI address (`--device 0000:03:00.0 ...`). Builds use as many
   compile jobs as there are CPUs, at most 8; `--jobs N` changes that.

3. Install the tool and enroll the profile. `--dry-run` shows what would change.

   ```sh
   sudo ./nvbios system install --repository "$PWD"
   sudo /usr/local/bin/nvbios system enroll --profile "$PWD/gpu-profile/profile.json"
   ```

4. Build the modules and the boot entry, which becomes the default, then turn on automatic rebuilds after
   updates. Building takes a few minutes.

   ```sh
   sudo /usr/local/bin/nvbios system reconcile --kernel "$(uname -r)"
   sudo /usr/local/bin/nvbios system enable --kernel "$(uname -r)"
   sudo /usr/local/bin/nvbios system status
   ```

   Ubuntu fixes some NVIDIA build failures on its own kernels in its DKMS package, not in the source: the
   `PATCH[n]` entries of `/usr/src/nvidia-VERSION/dkms.conf` (for example the fixes its 7.0 kernels need). They come
   with `nvidia-dkms-VERSION-open`, which `nvidia-driver-VERSION-open` installs; `nvidia-headless-no-dkms-VERSION-open`
   has no `dkms.conf`, so install `nvidia-dkms-VERSION-open` as well. `reconcile` applies the ones DKMS would apply for
   the kernel it builds for, in the same order and before the override patch, and builds a kernel again when a new
   package revision changes them. A `--driver-source` you supplied gets them too, and a patch that is already in it is
   detected and left as it is.

   Local overrides for the `nvidia` DKMS module are read after the package configuration, in this order:
   `/etc/dkms/nvidia.conf`, `nvidia-VERSION.conf`, `nvidia-VERSION-KERNEL.conf`, and
   `nvidia-VERSION-KERNEL-ARCH.conf` in the same directory. Later assignments replace earlier ones. Patch files in
   `/etc/dkms/nvidia/patches/` take precedence over the package's patches.

   Configuration is read, never executed. Literal `PATCH`, `PATCH_MATCH` and `PRE_BUILD` directives are supported;
   source-preparation syntax that needs arbitrary shell evaluation stops the build with an explanation.
   `reconcile --dry-run` shows the selected inputs without running a script. Each patch must apply as DKMS applies
   it (exactly, or with GNU patch's default fuzz) and must leave the files read by the override patch unchanged.

   A selected executable `PRE_BUILD` runs after the distribution patches and before the override patch, with the
   build's privileges, a 120-second timeout and its output in the build log. It runs on disposable copies: package
   scripts use the copied DKMS source root, while `/etc/dkms/nvidia/` script overrides use a copied support directory.
   This is not a security sandbox: scripts must be trusted, and hardcoded absolute paths are not redirected. Additional
   source helpers must already be in the selected driver source. Only literal arguments and the `kernelver`, `arch`
   and `kernel_source_dir` substitutions are supported. A failing script or an edit to an override anchor blocks
   publication. Configuration, patch and script changes invalidate cached builds and are checked again after building.

   Without a package `dkms.conf`, as with the `.run` driver, nothing changes. `sudo nvbios system status` lists the
   preparation under `distribution_patches` (for a failed build, also under `last_attempt`); the per-kernel status
   keeps the input hashes, and any PRE_BUILD failure names its log. These paths have synthetic tests, not a hardware
   update test. Other DKMS module names and dynamic configuration are outside this preparation adapter.

5. Reboot. Your normal entry stays in the boot menu. After the reboot, `sudo nvbios system status` compares the
   loaded module and parameters with the prepared ones.

## Updating an existing loader installation
49:| RHEL family, Debian/Ubuntu, Arch/CachyOS/EndeavourOS, systemd-boot, UKI, Secure Boot (all with the `.run` driver) | **Experimental**: users report it working on Ubuntu, Kubuntu, Debian, CachyOS and Arch Linux; the maintainer only uses Fedora |
50:| NVIDIA drivers from a package manager (RPM Fusion, NVIDIA repos, apt, pacman), open kernel modules 615+ | **Experimental**: a user reports it working on Ubuntu 26.04 with apt, with the source registered by hand; the automatic download after a driver upgrade has synthetic tests only |
51-| NixOS with NVIDIA 615+ open kernel modules, through the [NixOS module](#nixos) instead of `nvbios system` | **Experimental**: evaluated and built in a container with nixos-unstable (620.73.04) and with NixOS 26.05 plus `mkDriver`; not yet booted on hardware |
52-| rpm-ostree, proprietary NVIDIA kernel modules, drivers older than 615 | Not supported |
53-
--
56:NVIDIA's repositories and Arch install the whole tree, which is compared whole. RPM Fusion and Ubuntu install only
57-kernel-open, so the tag's top-level Makefiles and `src/` are trusted on GitHub's TLS alone
58-(`cross_check: kernel-open-only` in `nvbios system status`).
59-Offline, with a P2P profile, or on any mismatch, it moves its modules aside and selects the newest normal entry whose
--
67:laptops alike (Ada laptop GPUs: see below).
68-
69-Ada GSP firmware loads at most 512 KiB, counted from the payload's legacy image, so Ada payloads must be relocated
70-with Vix Editor:
--
76:- Ada laptop GPUs (GeForce and RTX Ada), with `--representation ada-relocated-v2` (0.1.52 or newer): the
77:  tables above the limit go into the unused FWSEC_DBG firmware slot. Experimental: one RTX 4070 Laptop GPU has loaded
78-  such a payload through another override tool, and this loader has not loaded one yet.
79-
80-Ampere GA102–GA107 has the same known **512 KiB GSP load limit**, counted from the
--
202:  require `clang` and `lld` (detected automatically from the kernel configuration, matching DKMS). With DNF5, also
203:  `libdnf5-plugin-actions`. For a distribution's DKMS build fixes (step 4 of Install), also GNU `patch`, which Ubuntu
204:  installs with `dkms`.
205-- GRUB with `GRUB_DEFAULT=saved` and `GRUB_ENABLE_BLSCFG=true` (Fedora's defaults). On other GRUB systems
206:  (Ubuntu, Debian), set `GRUB_DEFAULT=saved` in `/etc/default/grub` and run `sudo update-grub`. Btrfs subvolume layouts
207-  (such as `/@/boot/...` or `/@boot/...` on Arch and CachyOS) are supported. Leave the saved entry
208-  unset or set it by id, never by menu position: after `sudo grub-set-default 0`, `reconcile` stops with
209-  `foreign or unrelated boot default preserved`. The id to use is the normal entry that `prepare` records as
