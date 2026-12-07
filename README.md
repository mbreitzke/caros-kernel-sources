# carOS kernel sources

GPL source code for the kernel-side parts of **carOS**, an Android 16 firmware for the ROCO K706 / QF001 head unit
(Unisoc UIS7862s / UMS512).

carOS consists of the unit's factory kernel and vendor partition, a TrebleDroid generic system image and our own additions.
This repository covers the kernel side:

| Component | In carOS | Source |
|---|---|---|
| Linux kernel 4.14.133 | the **factory boot image, unmodified** | not published by the device manufacturer, see [Kernel](#kernel) |
| Mali-G52 kernel driver r27p0 (`mali_gondul_r27p0.ko`) | **built by us**, added to the vendor partition | [`mali-gondul-r27p0/`](mali-gondul-r27p0/), complete, with our changes |

## Kernel

carOS does not build or modify the kernel. The update package carries the `boot.img` of the factory firmware byte for byte:

- factory firmware of 20 July 2026 for the ROCO K706 / QF001;
- kernel 4.14.133, arm64, SMP PREEMPT;
- `boot.img` sha256 `fa1bb37a9f0b2c764e716dfdfe4d3a22ca895bf77f9ab80c8692c297222e8a66`.

The device tree overlay (`dtbo`) is the factory image as well. The recovery image in the package also contains a factory kernel
binary, taken unchanged from the factory recovery image; we change only the ramdisk of that image. The factory kernel modules
(partition `socko`) are not part of the carOS package and stay as they are on the unit.

**We have no source for this kernel build.** The device manufacturer has not published it, and we could not obtain it. The closest
public source we know of is the Unisoc UMS512 board support package at the same kernel version:
<https://github.com/Iscle/android_kernel_unisoc_ums512> (commit `9d88b309b1eaf38f7bdf910f094af530d3178fe7`). It is not the
manufacturer's tree. 31 options of the factory configuration have no counterpart there:

- the touch-screen drivers (Goodix GT9XX with touch key learning, Focaltech, Himax, Jadard, Sitronix, Synaptics, AXS),
- the reverse gear input driver (`CONFIG_INPUT_BACK_DET`),
- two audio codecs (AK7604, AK7738).

We used that tree only as the build environment for the Mali module.

[`kernel/device.config`](kernel/device.config) is the configuration of the factory kernel, read from the kernel image itself
(`CONFIG_IKCONFIG`).

## Mali-G52 kernel driver r27p0

The factory firmware loads the Mali driver r21p0. carOS adds the newer r27p0 driver so that Vulkan works with the matching r27p0
user-space driver. The factory module stays in place as the fallback.

| | |
|---|---|
| Upstream | <https://github.com/realme-kernel-opensource/realme_C21Y-AndroidR-kernel-source>, commit `3e85eafa35a4915079900d50834fb184a05c65db`, directory `drivers/modules/kernel4.14/gpu/gondul` |
| Licence | GPL-2.0 (see the file headers and [`COPYING`](COPYING)) |
| Source here | [`mali-gondul-r27p0/`](mali-gondul-r27p0/): the upstream `Makefile` and `mali/`; `build.sh` is ours |
| Module in carOS | `/vendor/mali_gondul_r27p0.ko`, 1,305,568 bytes, sha256 `377b958724aa8038c0fb977c9e58b476b0859dd2870c0ec127c4c8c4393a12b8` |
| `modinfo` | `version r27p0-01eac0 (UK version 11.29)`, `vermagic 4.14.133 SMP preempt mod_unload modversions aarch64`, `srcversion 533BB7E5866E52F63B9ACCB` |
| Shipped in | carOS v1.29. To our knowledge every public carOS release carries this same file; the module was built on 5 August 2026 |

The first commit of this repository, tagged `upstream-realme-c21y-3e85eafa`, is the upstream directory as it is (449 files). Our
changes are separate commits on top. To see exactly what we changed:

```bash
git diff upstream-realme-c21y-3e85eafa main -- mali-gondul-r27p0/mali
```

1. `mali_kbase_kinstr_jm.c`, `mali_kbase_kinstr_jm.h`: the job-manager instrumentation gate is a plain `atomic_t` instead of a static
   key. This keeps every symbol the module imports within the set whose version checksums we could confirm against the factory
   kernel.
2. `platform/sharkl5Pro/mali_kbase_config_sharkl5Pro.c`: the syscon `mem_repaired_flag` does not exist in this board's device tree.
   The driver now skips the read instead of passing an invalid pointer to `regmap_read`, which crashed the kernel when the module
   was loaded. Without the syscon the driver behaves like the factory r21p0 driver. The kernel log message of this change
   (`pr_warn`) is in German; it is kept because it is part of the module as shipped.
3. `Kbuild`: three warning options (`-Wno-error -Wno-strict-prototypes -Wno-implicit-function-declaration`).

### Building

The module must match the factory kernel's symbol versions (`CONFIG_MODVERSIONS`). That depends on the compiler: with the
toolchain below, all 300 imported symbols carry the checksums of the factory kernel. A GCC 8.5 build matched 59 % of them.

Toolchain:
- Clang `r353983c` (clang 9.0.3) from the Android prebuilts:
  `https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/heads/android10-dev/clang-r353983c.tar.gz`
- GNU binutils for `aarch64-linux-` (we used the kernel.org crosstool package GCC 8.5.0, binutils 2.36.1)

Kernel tree, needed for the headers and `Module.symvers`:

```bash
REPO=/path/to/caros-kernel-sources
git clone https://github.com/Iscle/android_kernel_unisoc_ums512 ums512-kernel
cd ums512-kernel
git checkout 9d88b309b1eaf38f7bdf910f094af530d3178fe7
git apply $REPO/kernel/patches/0001-devfreq-sprd-include-path.patch   # first change the absolute path in it to this tree
cp $REPO/kernel/build.config .config
touch .scmversion                                                     # keeps vermagic at "4.14.133" without "+"
export PATH=<clang-r353983c>/bin:<aarch64-linux binutils>/bin:$PATH
make -j$(nproc) ARCH=arm64 CC=clang-9 HOSTCC=gcc CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux- \
     KCFLAGS="-Wno-error" Image modules
```

[`kernel/build.config`](kernel/build.config) is the configuration we built this tree with: the factory configuration after
`make olddefconfig` in the public tree, which drops the 31 options named above. With a recent host GCC we also needed
`HOSTCFLAGS="-fcommon -Wno-implicit-function-declaration -Wno-int-conversion -Wno-implicit-int"` for the kernel's host tools.

Module:

```bash
KERNEL=/path/to/ums512-kernel CLANG=/path/to/clang-r353983c BINUTILS=/path/to/aarch64-linux/bin \
    $REPO/mali-gondul-r27p0/build.sh
```

The script builds `mali/mali_gondul.ko` and writes the debug-stripped module, which is what carOS ships.

### Verification

On 7 December 2026 we rebuilt the module from this repository with `build.sh`, using the kernel tree and toolchain above:

- Built at the path of our original build (`/root/mali-upgrade/gondul/drivers/modules/kernel4.14/gpu/gondul/mali`), the result is
  **byte-identical** to the module in carOS (sha256 `377b9587…`).
- The comments of our second change were translated from German to English for this repository, with the line numbers kept.
  The rebuild above was made from the translated source.
- The driver embeds absolute source paths (405 strings in the stripped module). Built at another path, the checksum, the size
  and the `srcversion` differ; `version` and `vermagic` stay the same.

### How carOS loads it

An init service in the vendor partition loads the module early at boot, before the line that loads the factory r21p0 module. After
three failed attempts the service gives up and the factory module is used.

## Other open-source parts of carOS

- System image: TrebleDroid Android 16 generic system image, build `ci-20250617` (<https://github.com/TrebleDroid>), based on AOSP.
- carOS apps and scripts are our own work and are not covered by this repository.

## Licence of this repository

The Mali driver is licensed under GPL-2.0 by its copyright holders (see the file headers). `build.sh`, the kernel patch and this
README are ours and are provided under GPL-2.0 as well. [`COPYING`](COPYING) is the licence text as shipped with the Linux kernel.

## Contact

Questions about these sources: open an issue in this repository.
