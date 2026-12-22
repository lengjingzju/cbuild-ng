############################################
# SPDX-License-Identifier: MIT             #
# Copyright (C) 2021-.... Jing Leng        #
# Contact: Jing Leng <lengjingzju@163.com> #
# https://github.com/lengjingzju/cbuild-ng #
############################################

COLORECHO      := $(if $(findstring dash,$(shell readlink /bin/sh)),echo,echo -e)
TOLOG          ?= $(if $(filter -s,$(MFLAG)),1>/dev/null)
PREAT          ?= @

INSTALL_HDR    ?= $(PACKAGE_NAME)
SEARCH_HDRS    ?= $(PACKAGE_DEPS)
ifneq ($(NATIVE_BUILD),y)
PACKAGE_ID     := $(PACKAGE_NAME)
else
PACKAGE_ID     := $(PACKAGE_NAME)-native
endif

ENV_BUILD_TYPE ?= optimized
ifeq ($(ENV_BUILD_TYPE),debug)
OPTIMIZER_FLAG ?= -O0 -g -ggdb
else ifeq ($(ENV_BUILD_TYPE),release)
OPTIMIZER_FLAG ?= -O3
else ifeq ($(ENV_BUILD_TYPE),minsize)
OPTIMIZER_FLAG ?= -Os -g -ggdb
else
OPTIMIZER_FLAG ?= -O2 -g -ggdb
endif

ifneq ($(ENV_BUILD_MODE),yocto)

ifneq ($(NATIVE_BUILD),y)
ENV_CROSS_ROOT ?= $(shell pwd)
WORKDIR        ?= $(ENV_CROSS_ROOT)/objects/$(PACKAGE_NAME)
SYS_PREFIX     ?= $(ENV_CROSS_ROOT)/sysroot
ifneq ($(CROSS_DESTDIR), )
INS_PREFIX     := $(CROSS_DESTDIR)
endif
ifneq ($(GLOBAL_SYSROOT),y)
DEP_PREFIX     ?= $(WORKDIR)/sysroot
else
DEP_PREFIX     ?= $(SYS_PREFIX)
endif
else # NATIVE_BUILD
ENV_NATIVE_ROOT?= $(shell pwd)
WORKDIR        ?= $(ENV_NATIVE_ROOT)/objects/$(PACKAGE_NAME)
SYS_PREFIX     ?= $(ENV_NATIVE_ROOT)/sysroot
ifneq ($(NATIVE_DESTDIR), )
INS_PREFIX     := $(NATIVE_DESTDIR)
endif
ifneq ($(GLOBAL_SYSROOT),y)
DEP_PREFIX     ?= $(WORKDIR)/sysroot-native
else
DEP_PREFIX     ?= $(SYS_PREFIX)
endif
endif # NATIVE_BUILD

INS_SUBDIR     ?= /usr
INS_TOPDIR     ?= $(WORKDIR)/image
INS_PREFIX     ?= $(WORKDIR)/image
OBJ_SUBDIR     ?=
OBJ_PREFIX     ?= $(WORKDIR)/build$(OBJ_SUBDIR)
ifneq ($(GLOBAL_SYSROOT),y)
PATH_PREFIX    ?= $(WORKDIR)/sysroot-native
else
PATH_PREFIX    ?= $(ENV_NATIVE_ROOT)/sysroot
endif

else # ENV_BUILD_MODE

# WORKDIR should be exported by yocto recipe.
# Yocto doesn't have SYS_PREFIX INS_TOPDIR INS_SUBDIR
ifneq ($(NATIVE_BUILD),y)
INS_PREFIX     ?= $(WORKDIR)/image
DEP_PREFIX     ?= $(WORKDIR)/recipe-sysroot
else # NATIVE_BUILD
INS_PREFIX     ?= $(WORKDIR)/image/$(WORKDIR)/recipe-sysroot-native
DEP_PREFIX     ?= $(WORKDIR)/recipe-sysroot-native
endif # NATIVE_BUILD

OBJ_SUBDIR     ?=
OBJ_PREFIX     ?= $(WORKDIR)/build$(OBJ_SUBDIR)
PATH_PREFIX    ?= $(WORKDIR)/recipe-sysroot-native

endif # ENV_BUILD_MODE

ifneq ($(O), )
OBJ_PREFIX     := $(O)$(OBJ_SUBDIR)
endif

ifneq ($(DESTDIR), )
INS_PREFIX     := $(DESTDIR)
endif

ifneq ($(DEPDIR), )
DEP_PREFIX     := $(DEPDIR)
endif

# convert `#define XXXXX 0xabcdef` to `ab cd ed`, and remove the prefix 0 of `mn`
define get_version
$(shell cat $1 | grep '^#define.*$2' | \
	sed 's/.*0x\([0-9]\{2\}\)\([0-9]\{2\}\)\([0-9]\{2\}\)/\1$3\2$3\3/g' | \
	sed 's/^0//g' | sed 's/$30/$3/g')
endef

define link_hdrs
$(addprefix -I,$(addprefix $(DEP_PREFIX),/include /usr/include) \
	$(if $(SEARCH_HDRS),$(wildcard \
	$(addprefix $(DEP_PREFIX)/include/,$(SEARCH_HDRS)) \
	$(addprefix $(DEP_PREFIX)/usr/include/,$(SEARCH_HDRS)) \
)))
endef

ifeq ($(KERNELRELEASE), )

comma          :=,
define link_libs
$(addprefix -L,$(addprefix $(DEP_PREFIX),/lib /usr/lib)) \
$(addprefix -Wl$(comma)-rpath-link=,$(addprefix $(DEP_PREFIX),/lib /usr/lib))
endef

ifneq ($(filter y,$(NATIVE_DEPEND) $(NATIVE_BUILD)), )
export PATH:=$(shell echo $(addprefix $(PATH_PREFIX),/bin /usr/bin /sbin /usr/sbin)$(if $(PATH),:$(PATH)) | sed 's/ /:/g')
export LD_LIBRARY_PATH:=$(shell echo $(addprefix $(PATH_PREFIX),/lib /usr/lib)$(if $(LD_LIBRARY_PATH),:$(LD_LIBRARY_PATH)) | sed 's/ /:/g')
endif

ifneq ($(LICFILE), )
ifneq ($(ENV_BUILD_MODE),yocto)
ifneq ($(NATIVE_BUILD),y)
LICPATH        ?= $(SRC_PATH)
LICDEST        ?= $(INS_PREFIX)
define install_lics
	$(ENV_TOOL_DIR)/process_sysroot.sh license $(LICPATH) $(LICDEST) $(PACKAGE_NAME) "$(LICFILE)"
endef
endif
endif
endif

ifeq ($(install_lics), )
define install_lics
	true
endef
endif

# yocto envs should be exported by yocto recipe.

ifneq ($(ENV_BUILD_MODE),yocto)

define ft-config
ifneq ($(NATIVE_BUILD),y)
FT_CONFIG       += $$(if $$(filter y,$$($1)),$2,$3)
$(if $(filter y,$(CACHE_BUILD)),CACHE_APPENDS   += $1=$$($1))
else
FT_CONFIG       += $$(if $$(filter y,$$($1_NATIVE)),$2,$3)
$(if $(filter y,$(CACHE_BUILD)),CACHE_APPENDS   += $1_NATIVE=$$($1_NATIVE))
endif
endef

define FT-CONFIG
FT_CONFIG       += $$(if $$(filter y,$$($1)),$2,$3)
$(if $(filter y,$(CACHE_BUILD)),CACHE_APPENDS   += $1=$$($1))
endef

define imake-config
ifneq ($(NATIVE_BUILD),y)
ifeq ($$($1),y)
CPFLAGS        += $2
LDFLAGS        += $3
endif
CHECK_INFO     += $1=$$($1)
else
ifeq ($$($1_NATIVE),y)
CPFLAGS        += $2
LDFLAGS        += $3
endif
CHECK_INFO     += $1_NATIVE=$$($1_NATIVE)
endif
endef

define IMAKE-CONFIG
ifeq ($$($1),y)
CPFLAGS        += $2
LDFLAGS        += $3
endif
CHECK_INFO     += $1=$$($1)
endef

PREPARE_SYSROOT := -s CROSS_DESTDIR=$(WORKDIR)/sysroot NATIVE_DESTDIR=$(WORKDIR)/sysroot-native \
                  NATIVE_BUILD= INSTALL_OPTION=link -C $(ENV_TOP_DIR) $(PACKAGE_ID)_psysroot

ifneq ($(DIS_PC_EXPORT),y)
export PKG_CONFIG_LIBDIR:=$(DEP_PREFIX)/usr/lib/pkgconfig
export PKG_CONFIG_PATH:=$(shell echo $(wildcard $(addprefix $(DEP_PREFIX),$(addsuffix /pkgconfig,/lib /usr/lib))) | sed 's@ @:@g')
endif

ifneq ($(NATIVE_BUILD),y)

ifneq ($(KERNEL_ARCH), )
ARCH           := $(KERNEL_ARCH)
export ARCH
endif

ifneq ($(ENV_BUILD_TOOL), )
ifneq ($(findstring /,$(ENV_BUILD_TOOL)), )
CROSS_TOOLPATH := $(shell dirname $(ENV_BUILD_TOOL))
CROSS_COMPILE  := $(shell basename $(ENV_BUILD_TOOL))
export PATH:=$(CROSS_TOOLPATH):$(PATH)
else
CROSS_COMPILE  := $(ENV_BUILD_TOOL)
endif
export CROSS_COMPILE
endif

ifeq ($(CC_TOOL),clang)
CC             := clang
CPP            := clang -E
CXX            := clang++
AS             := llvm-as
LD             := lld
AR             := llvm-ar
RANLIB         := llvm-ranlib
OBJCOPY        := llvm-objcopy
STRIP          := llvm-strip
else
CC             := $(CROSS_COMPILE)gcc
CPP            := $(CROSS_COMPILE)gcc -E
CXX            := $(CROSS_COMPILE)g++
AS             := $(CROSS_COMPILE)as
LD             := $(CROSS_COMPILE)ld
# Enabling LTO requires loading a plugin, ar/nm/ranlib do not add it automatically,
# which is why we switched to using gcc-ar/gcc-nm/gcc-ranlib.
AR             := $(CROSS_COMPILE)gcc-ar
RANLIB         := $(CROSS_COMPILE)gcc-ranlib
OBJCOPY        := $(CROSS_COMPILE)objcopy
STRIP          := $(CROSS_COMPILE)strip
endif
export CC CXX CPP AS LD AR RANLIB OBJCOPY STRIP

else # NATIVE_BUILD

undefine ARCH
undefine CROSS_COMPILE
undefine KERNEL_ARCH
undefine KERNEL_VER
undefine KERNEL_SRC
undefine KERNEL_OUT

unexport ARCH
unexport CROSS_COMPILE
unexport KERNEL_ARCH
unexport KERNEL_VER
unexport KERNEL_SRC
unexport KERNEL_OUT

ifeq ($(CC_TOOL),clang)
CC             := clang
CPP            := clang -E
CXX            := clang++
AS             := llvm-as
LD             := lld
AR             := llvm-ar
RANLIB         := llvm-ranlib
OBJCOPY        := llvm-objcopy
STRIP          := llvm-strip
else
CC             := gcc
CPP            := gcc -E
CXX            := g++
AS             := as
LD             := ld
AR             := ar
RANLIB         := ranlib
OBJCOPY        := objcopy
STRIP          := strip
endif
export CC CXX CPP AS LD AR RANLIB OBJCOPY STRIP

endif # NATIVE_BUILD

ifeq ($(CC_TOOL),clang)
ifeq ($(CROSS_COMPILE), )
clang_ldflags  := -fuse-ld=lld
else  # CROSS_COMPILE
CROSS_SYSROOT  := $(shell PATH=$(PATH) $(CROSS_COMPILE)gcc -print-sysroot)
ifeq ($(CROSS_SYSROOT),/)
CROSS_SYSROOT  := /usr/$(patsubst %-,%,$(CROSS_COMPILE))
endif
clang_cpflags  := --target=$(patsubst %-,%,$(CROSS_COMPILE)) --sysroot=$(CROSS_SYSROOT)
clang_ldflags  := $(clang_cpflags) -fuse-ld=lld
clang_gccdir   := $(shell LANG=en_US PATH=$(PATH) $(CROSS_COMPILE)gcc -print-search-dirs | grep "^libraries:" | cut -d '=' -f 2 | cut -d ':' -f 1)
clang_ldflags  += -L$(clang_gccdir) -Wl,-rpath-link=$(clang_gccdir) -B$(clang_gccdir)
ifeq ($(USING_CLANG_CXX_BUILD),y)
# Cross-compiling C++ requires providing C++ headers and libraries of LLVM.
# For example, cross compile aarch64 on Debian, the following packages need to be installed:
# sudo dpkg --add-architecture arm64
# sudo apt update && sudo apt install libc++-dev:arm64 libc++abi-dev:arm64
# Note: CMake failed to cross compile with clang because it did not use the set ldflags
#       during the try_compile phase. While IMake does not have this issue.
clang_incdir   ?= /usr/include/c++/v1
clang_libdir   ?= /usr/lib/$(shell echo $(CROSS_COMPILE) | sed 's/-$$//')
clang_cpflags  += -I$(clang_incdir)
clang_ldflags  += -L$(clang_libdir) -Wl,-rpath-link=$(clang_libdir) -stdlib=libc++
endif # USING_CLANG_CXX_BUILD
endif # CROSS_COMPILE
endif # clang

endif # ENV_BUILD_MODE

# Defines the GNU standard installation directories
# Note: base_*dir and hdrdir are not defined in the GNUInstallDirs
# GNUInstallDirs/Autotools: https://www.gnu.org/prep/standards/html_node/Directory-Variables.html
# CMake: https://cmake.org/cmake/help/latest/module/GNUInstallDirs.html
# Meson: https://mesonbuild.com/Builtin-options.html#directories
# Yocto: https://git.yoctoproject.org/poky/tree/meta/conf/bitbake.conf

base_bindir    := /bin
base_sbindir   := /sbin
base_libdir    := /lib
bindir         := /usr/bin
sbindir        := /usr/sbin
libdir         := /usr/lib
libexecdir     := /usr/libexec
hdrdir         := /usr/include/$(INSTALL_HDR)
includedir     := /usr/include
datarootdir    := /usr/share
datadir        := $(datarootdir)
infodir        := $(datadir)/info
localedir      := $(datadir)/locale
mandir         := $(datadir)/man
docdir         := $(datadir)/doc
sysconfdir     := /etc
servicedir     := /srv
sharedstatedir := /com
localstatedir  := /var
runstatedir    := /run

endif # KERNELRELEASE
