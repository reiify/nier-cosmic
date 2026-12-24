# The Quickshell bundle

Ubuntu and Pop!_OS 24.04 have no Quickshell, and their Qt 6.4 is too old to build it. This folder builds Quickshell with only
what the menu uses and packs it with the Qt files it loads. Everything else (graphics drivers, Wayland, fonts, the C and C++
libraries) comes from the system. It runs on Ubuntu 24.04 and anything newer, from any folder.

```sh
packaging/build.sh        # needs Docker; the result is in packaging/out
```

`versions` says what goes in, with checksums. `../bundle.lock` names the one archive that `install.sh` accepts, by its SHA-256;
if that archive lies in `packaging/out`, the installer takes it from there instead of downloading it.

To publish a new bundle: change `versions` (raise `RELEASE` if only the recipe changed), build, put the archive into a GitHub
release named as in `URL` of `bundle.lock`, and write its name and checksum there.

The archive contains Quickshell and Qt under the LGPL-3.0; the texts and the places of the sources are in its `licenses` folder.
