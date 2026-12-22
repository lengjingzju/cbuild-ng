# kconfig

This kconfig is from the Linux kernel (linux-7.4), retaining only the menuconfig implementation and adding configuration to specify the output locations.

* The additional configurations are as follows:
    * `--configpath`     : Specify the config path, default is '.config'
    * `--autoconfigpath` : Specify the auto config path, default is 'include/config/auto.conf'
    * `--autoheaderpath` : Specify the auto header path, default is 'include/generated/autoconf.h'
    * `--rustccfgpath`   : Specify the rustc config path, default is 'include/generated/rustc_cfg'

By adding configurations, it is possible to support the separation of configuration output and source code.

Users can refer to [inc.conf.mk](https://github.com/lengjingzju/cbuild-ng/blob/main/scripts/core/inc.conf.mk) of cbuild-ng to use the project.

---

The kconfig source code of this project comes from the `scripts/include` and `scripts/kconfig` directories of the Linux kernel. The specific source code modifications are as follows:

1. The source directory structure has been adjusted to retain only the `conf` / `mconf` implementations; the source code for other implementations (`gconf`, `nconf`, `qconf`) has been deleted.
2. The `Makefile` is a self-written build script; `mconf-cfg.sh` remains at an older version (keep it unchanged during updates).
3. The `confpath.h` / `confpath.c` source files are newly added to provide interfaces for setting and getting configuration (keep them unchanged during updates).
4. The `confdata.c` source file has been modified to preferentially obtain data from the configuration, and only then from environment variables as before (compare and update during updates).
5. Command-line parameters have been added to the `conf.c` / `mconf.c` source files to specify the configuration output path (compare and update during updates).
6. Except for the source files mentioned above, all other source code remains consistent with the Linux source code (overwrite directly during updates).

---

The compile commands are as follows:

```sh
# users should install "flex, bison, libncurses-dev" first.
make O=<output_path> && make O=<output_path> DESTDIR=<install_path> install
```
