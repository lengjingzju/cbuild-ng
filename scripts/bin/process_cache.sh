#!/bin/bash

############################################
# SPDX-License-Identifier: MIT             #
# Copyright (C) 2021-.... Jing Leng        #
# Contact: Jing Leng <lengjingzju@163.com> #
############################################

usage() {
    echo "========================================"
    echo -e "\033[34mUsage: '$0 -m method -r result -p package -v version -n -s srcfile -o outdir -i insdir -g grade -c checksum -d depends -a appends -u url -A artifact -V verbose\033[0m"
    echo -e "\033[34moptions:\033[0m"
    echo -e "\033[34m-m method\033[0m       : Specify the method: check pull push post setforce set1force unsetforce"
    echo                   "    check       : Check if cache is available, create result file if it is matched"
    echo                   "                  Necessary options are '-m -p -o -i -g -r'; Optional options are '-s -c -d -u -v -A'"
    echo                   "    pull        : Decompress the image package to outdir"
    echo                   "                  Necessary options are '-m -p -o -i -g'"
    echo                   "    push        : Compress the image dir in outdir to image package"
    echo                   "                  Necessary options are '-m -p -o -i -g'; Optional options are '-s -c -d -v'"
    echo                   "    post        : Post the image package to the artifact repository"
    echo                   "                  Necessary options are '-m -p -o -i -g -A'; Optional options are '-s -c -d -v'"
    echo                   "    setforce    : Set force build from source code"
    echo                   "                  Necessary options are '-m -p -o'"
    echo                   "    set1force   : Set force build from source code once"
    echo                   "                  Necessary options are '-m -p -o'"
    echo                   "    unsetforce  : Unset force build from source code"
    echo                   "                  Necessary options are '-m -p -o -i'"
    echo -e "\033[34m-r result\033[0m       : Specify the result file to indicate MATCH status"
    echo -e "\033[34m-p package\033[0m      : Specify the package name"
    echo -e "\033[34m-v version\033[0m      : Specify the package version"
    echo -e "\033[34m-n\033[0m              : Specify the package is native package"
    echo -e "\033[34m-s srcname\033[0m      : Specify the download package name"
    echo -e "\033[34m-o outdir\033[0m       : Specify the output path"
    echo -e "\033[34m-i insdir\033[0m       : Specify the install dir name, it's INS_TOPDIR"
    echo -e "\033[34m-g grade\033[0m        : Specify the grade number in cache_grades"
    echo                   "    For Example : If cache_grades is 'socname cortex-a55 armv8-a aarch64', 1 means socname, 2 means cortex-a55, 3 means armv8-a, 4 means aarch64"
    echo -e "\033[34m-c checksum\033[0m     : Specify extra files and dirs to checksum, dirs support the following grammar"
    echo                   "    Dir Grammar : findpaths:findstrs:ignoredirs:ignorestrs, multiple items in subitems can be separated by '|'"
    echo                   "    For Example : 'srca|srcb:*.c|*.h', 'src::.git:*.o|*.d'"
    echo -e "\033[34m-d depends\033[0m      : Specify the depends manually instead of automatically analyzing global DEPS and .config, 'none' means no depends"
    echo -e "\033[34m-a appends\033[0m      : Specify the append strings"
    echo -e "\033[34m-u url\033[0m          : Specify the package download url, the format needs to be '[type]url'"
    echo                   "    For Example : '[tar]url', '[zip]url', '[git]url', '[svn]url'"
    echo -e "\033[34m-A artifact\033[0m     : Specify the artifact mode"
    echo -e "\033[34m-V verbose\033[0m      : Specify the verbose mode, log file is outdir/package-cache.log"
    echo "========================================"
}

fetchtool=${ENV_TOOL_DIR}/fetch_package.sh
machinetool=${ENV_TOOL_DIR}/process_machine.sh

cmd="$0 $*"
method=
matchfile=
package=
packname=
version=
cache_grades=$(uname -m)-host
cache_prefix=
native=""
srcname=
outdir=
insdir=
grade=
checksum=
depends=
appends=
url=
artifact=
verbose=1

while getopts "m:r:p:v:ns:o:i:g:c:d:a:u:A:V:h" opt; do
    case $opt in
        m) method=$OPTARG;;
        r) matchfile=$OPTARG;;
        p) package=$OPTARG;;
        v) version=$OPTARG;;
        n) native=$(uname -m);;
        s) srcname=$OPTARG;;
        o) outdir=$OPTARG;;
        i) insdir=$OPTARG;;
        g) grade=$OPTARG;;
        c) checksum=$OPTARG;;
        d) depends=$OPTARG;;
        a) appends=$OPTARG;;
        u) url=$OPTARG;;
        A) artifact=$OPTARG;;
        V) verbose=$OPTARG;;
        h) usage; exit 0;;
        *) echo -e "\033[31mERROR: invalid option: '-$opt'\033[0m"; usage; exit 1;;
    esac
done

if [ ! -z "${grade}" ]; then
    if [ -z "${native}" ]; then
        packname=${package}
        if [ ! -z "${ENV_BUILD_SOC}" ]; then
            cache_grades=$(${machinetool} cache_grades)
        fi
        grade_num=$(echo ${cache_grades} | wc -w)
        grade_sel=${grade}
        if [ ${grade_sel} -gt ${grade_num} ]; then
            grade_sel=${grade_num}
        fi
        cache_prefix=$(echo ${cache_grades} | cut -d ' ' -f ${grade_sel})
    else
        packname=${package}-native
        cache_prefix=${native}
    fi
fi

checktool=md5sum
checktmp1=${outdir}/${package}-checktmp1
checktmp2=${outdir}/${package}-checktmp2
checkfile=${outdir}/${package}-checksum
forcefile=${outdir}/${package}-force
confpath=${ENV_CFG_ROOT}/.config
targetpath=${ENV_CFG_ROOT}/Target

wlog() {
    if [ $(echo "$1" | grep -c "ERROR:\|WARNING:") -ne 0 ]; then
        if [ $(echo "$1" | grep -c "ERROR:") -ne 0 ]; then
            echo -e "\033[31m$1\033[0m" >&2
        else
            echo -e "\033[33m$1\033[0m"
        fi
    fi

    if [ ${verbose} -eq 1 ]; then
        echo "$1" >> ${outdir}/${package}-cache.log
    fi
}

echo_params() {
    mkdir -p ${outdir}
    wlog
    wlog
    wlog "==================== $(date '+%Y-%m-%d %H:%M:%S') ===================="
    wlog "INFO: cmd: ${cmd}"
    wlog "method   = ${method}"
    wlog "matchfile= ${matchfile}"
    wlog "package  = ${package}"
    wlog "version  = ${version}"
    wlog "native   = ${native}"
    wlog "srcname  = ${srcname}"
    wlog "outdir   = ${outdir}"
    wlog "insdir   = ${insdir}"
    wlog "grade    = ${grade}"
    wlog "checksum = ${checksum}"
    wlog "depends  = ${depends}"
    wlog "appends  = ${appends}"
    wlog "url      = ${url}"
    wlog "artifact = ${artifact}"
    wlog "verbose  = ${verbose}"
    wlog "============================================================"
}

check_env() {
    if [ -z "$(which wget)" ]; then
        wlog "ERROR: please install wget first."
        exit 1
    fi

    if [ "${url:1:3}" = "git" ] && [ -z "$(which git)" ]; then
        wlog "ERROR: please install git first."
        exit 1
    fi

    if [ "${url:1:3}" = "svn" ] && [ -z "$(which svn)" ]; then
        wlog "ERROR: please install svn first."
        exit 1
    fi

    if [ -z "$(which ${checktool})" ]; then
        wlog "ERROR: please install ${checktool} first."
        exit 1
    fi

    if [ -z "${ENV_DOWN_DIR}" ]; then
        wlog "ERROR: please export ENV_DOWN_DIR first."
        exit 1
    fi

    if [ -z "${ENV_CACHE_DIR}" ]; then
        wlog "ERROR: please export ENV_CACHE_DIR first."
        exit 1
    fi

    ret="ok"
    case ${method} in
        check)
            if [ -z "${package}" ] || [ -z "${outdir}" ] || [ -z "${insdir}" ] || [ -z "${grade}" ] || [ -z "${matchfile}" ]; then
                ret="fail"
            fi
            ;;
        pull)
            if [ -z "${package}" ] || [ -z "${outdir}" ] || [ -z "${insdir}" ] || [ -z "${grade}" ]; then
                ret="fail"
            fi
            ;;
        push)
            if [ -z "${package}" ] || [ -z "${outdir}" ] || [ -z "${insdir}" ] || [ -z "${grade}" ]; then
                ret="fail"
            fi
            ;;
        post)
            if [ -z "${package}" ] || [ -z "${outdir}" ] || [ -z "${insdir}" ] || [ -z "${grade}" ] || [ -z "${artifact}" ]; then
                ret="fail"
            fi
            ;;
        setforce|set1force)
            if [ -z "${package}" ] || [ -z "${outdir}" ]; then
                ret="fail"
            fi
            ;;
        unsetforce)
            if [ -z "${package}" ] || [ -z "${outdir}" ] || [ -z "${insdir}" ]; then
                ret="fail"
            fi
            ;;
        *)
            ret="fail"
            ;;
    esac

    if [ "${ret}" = "fail" ]; then
        wlog "ERROR: ${package}: necessary options are not setted all."
        usage
        exit 1
    fi
}

get_source_checksum() {
    if [ ! -z "${srcname}" ]; then
        wlog "get_source_checksum: ${ENV_DOWN_DIR}/${srcname}"
        if [ ! -z "${url}" ]; then
            fetch_flag=0
            if [ ! -e ${ENV_DOWN_DIR}/${srcname} ]; then
                fetch_flag=1
            elif [ -z "${version}" ]; then
                if [ "${url:1:3}" = "git" ] || [ "${url:1:3}" = "svn" ]; then
                    fetch_flag=1
                fi
            fi

            if [ $fetch_flag -eq 1 ]; then
                mkdir -p ${ENV_DOWN_DIR}/lock
                echo > ${ENV_DOWN_DIR}/lock/${srcname}.lock
                flock ${ENV_DOWN_DIR}/lock/${srcname}.lock -c "bash ${fetchtool} \"${url:1:3}\" \"${url:5}\" ${srcname}"
                wlog "INFO: fetchcmd: ${fetchtool} ${url:1:3} ${url:5} ${srcname}"
            fi
        fi

        if [ -f ${ENV_DOWN_DIR}/${srcname} ]; then
            ${checktool} ${ENV_DOWN_DIR}/${srcname} >> $checktmp1
        elif [ -d ${ENV_DOWN_DIR}/${srcname} ]; then
            if [ -e ${ENV_DOWN_DIR}/${srcname}/.git ]; then
                echo "$(cd ${ENV_DOWN_DIR}/${srcname} && git log -1 --pretty=format:%H)" >> $checktmp1
            elif [ -e ${ENV_DOWN_DIR}/${srcname}/.svn ]; then
                do_sync svn ${ENV_DOWN_DIR}/${srcname}
                echo "$(cd ${ENV_DOWN_DIR}/${srcname} && svn log -l 1 | sed -n '2p' | sed -E 's/^r([0-9]+)\s.*/\1/g')"  >> $checktmp1
            else
                wlog "ERROR: ${package}: only support git or svn in download source dir."
                exit 1
            fi
        else
            wlog "ERROR: ${package}: please download ${srcname} to ${ENV_DOWN_DIR} first."
            exit 1
        fi
    fi
}

depcache=""
get_one_depend_checksum() {
    local depname=$1

    if [ ! -z "${depname}" ]; then
        if [ -z "${native}" ] && [ "$(echo ${depname} | grep -c '\-native')" -eq 0 ]; then
            for prefixname in ${cache_grades}; do
                depcache=$(ls ${ENV_CACHE_DIR}/${prefixname}--${depname}--*--*.tar.gz 2>/dev/null)
                if [ ! -z "${depcache}" ]; then
                    echo ${depcache} | sed -E 's/.*--.*--(\w+).tar.gz/\1/g' >> ${checktmp1}
                    break
                else
                    depcache=""
                fi
            done
        else
            depcache=$(ls ${ENV_CACHE_DIR}/$(uname -m)--${depname}--*--*.tar.gz 2>/dev/null)
            if [ ! -z "${depcache}" ]; then
                echo ${depcache} | sed -E 's/.*--.*--(\w+).tar.gz/\1/g' >> ${checktmp1}
            else
                depcache=""
            fi
        fi
    fi
}

get_depend_checksum_auto() {
    local pkgname=$1

    if [ -z "${ENV_CFG_ROOT}" ]; then
        wlog "ERROR: when depends is not specified, please export ENV_CFG_ROOT first."
        exit 1
    fi
    if [ ! -e ${confpath} ] || [ ! -e ${targetpath} ]; then
        wlog "ERROR: when depends is not specified, ${confpath} and ${targetpath} must be existed."
        exit 1
    fi

    local depstr=$(cat ${targetpath} | grep "^${pkgname}=\".*\"")
    wlog "get_depend_checksum_auto: depstr: ${depstr}"
    if [ ! -z "${depstr}" ]; then
        local deps=$(echo "${depstr}" | sed -E "s/^${pkgname}=\"(.*)\".*/\1/g")
        wlog "get_depend_checksum_auto: deps: ${deps}"
        if [ ! -z "${deps}" ]; then
            local dep=""
            for dep in ${deps}; do
                local depname=""
                local headchar=${dep:0:1}
                local condition=""
                if [ "${headchar}" = "?" ] || [ "${headchar}" = "|" ]; then
                    dep=${dep:1}
                elif [ $(echo "${dep}" | grep -c "@") -ne 0 ]; then
                    condition=$(echo "${dep}" | cut -d '@' -f 2)
                    dep=$(echo "${dep}" | cut -d '@' -f 1)
                    headchar=""
                else
                    headchar=""
                fi

                local DEP=$(echo "${dep}" | tr 'a-z-' 'A-Z_')
                if [ $(grep -c "^CONFIG_${DEP}=y" ${confpath}) -eq 1 ]; then
                    if [ -z "${condition}" ]; then
                        depname="${dep}"
                    else
                        if [ $(grep -c "^${condition}=y" ${confpath}) -eq 1 ]; then
                            depname="${dep}"
                        fi
                    fi
                else
                    if [ "${headchar}" = "|" ]; then
                        if [ $(echo "${dep}" | grep -c "\-patch\-") -eq 0 ]; then
                            dep=prebuild-${dep}
                            DEP=PREBUILD_${DEP}
                        else
                            dep=$(echo "${dep}" | sed 's/_patch_/_unpatch_/g')
                            DEP=$(echo "${DEP}" | sed 's/_PATCH_/_UNPATCH_/g')
                        fi
                    fi
                    if [ $(grep -c "^CONFIG_${DEP}=y" ${confpath}) -eq 1 ]; then
                        depname="${dep}"
                    fi
                fi

                if [ ! -z "${depname}" ]; then
                    get_one_depend_checksum ${depname}
                    if [ -z "${depcache}" ]; then
                        wlog "depend (${depname}) of ${pkgname} isn't found."
                        get_depend_checksum_auto ${depname}
                    else
                        wlog "depfile: ${depcache}"
                    fi
                fi
            done
        fi
    fi
}

get_depend_checksum() {
    if [ -z "${depends}" ]; then
        get_depend_checksum_auto ${packname}
    elif [ "${depends}" = "none" ]; then
        : # do nothing
    else
        local depname=""
        for depname in depends; do
            get_one_depend_checksum ${depname}
            if [ -z "${depcache}" ]; then
                wlog "depend (${depname}) of ${packname} isn't found."
                get_depend_checksum_auto ${depname}
            else
                wlog "depfile: ${depcache}"
            fi
        done
    fi
}

get_extra_checksum() {
    wlog "extra_checksum: ${checksum}"
    if [ ! -z "${checksum}" ]; then
        for item in ${checksum}; do
            if [ $(echo ${item} | grep -c ':') -ne 0 ]; then
                findpaths=$(echo ${item}  | cut -d ':' -f 1 | sed 's/|/ /g')
                findstrs=$(echo ${item}   | cut -d ':' -f 2 | sed 's/|/ /g')
                ignoredirs=$(echo ${item} | cut -d ':' -f 3 | sed 's/|/ /g')
                ignorestrs=$(echo ${item} | cut -d ':' -f 4 | sed 's/|/ /g')

                for findpath in ${findpaths}; do
                    if [ ! -d ${findpath} ]; then
                        wlog "ERROR: ${package}: extra checksum path (${findpath}) isn't folder."
                        exit 1
                    fi
                done

                findcmd=$(echo find ${findpaths} -path \'*/.git\' -prune -o -path \'*/.svn\' -prune \
                    $(echo "${ignoredirs}" | sed "s:\([^ ]\+\):-o -path '*/\1' -prune:g") \
                    $(echo "${ignorestrs}" | sed "s:\([^ ]\+\):-o -name '\1' -prune:g"))

                if [ -z "${findstrs}" ]; then
                    findcmd="${findcmd} -o -type f -print"
                else
                    findcmd="${findcmd} -o -not -type f $(echo "${findstrs}" | sed "s:\([^ ]\+\):-o -name '\1' -print:g")"
                fi

                wlog "--------------------------- find ---------------------------"
                wlog "findpaths  = ${findpaths}"
                wlog "findstrs   = ${findstrs}"
                wlog "ignoredirs = ${ignoredirs}"
                wlog "ignorestrs = ${ignorestrs}"
                wlog "INFO: findcmd: ${findcmd}"
                wlog "------------------------------------------------------------"
                eval $findcmd | xargs ${checktool} >> ${checktmp1}
            elif [ -f ${item} ]; then
                ${checktool} ${item} >> ${checktmp1}
            elif [ -d ${item} ]; then
                find ${item} -type f -print | xargs ${checktool} >> ${checktmp1}
            else
                wlog "ERROR: ${package}: extra checksum path (${item}) isn't existed."
                exit 1
            fi
        done
    fi
}

get_checksum() {
    rm -f ${matchfile}
    rm -f ${checktmp1} ${checktmp2} ${checkfile}
    if [ "$1" = "check" ] && [ -e "${forcefile}" ]; then
        wlog "WARNING: Force Build ${package}."
        exit 0
    fi

    mkdir -p ${outdir}
    if [ -e "${forcefile}" ]; then
        if [ $(cat ${forcefile} | grep -c once) -eq 0 ]; then
            cp -f ${forcefile} ${checktmp1}
        else
            rm -f ${forcefile}
        fi
    fi

    get_source_checksum
    get_depend_checksum
    get_extra_checksum

    cat ${checktmp1} | cut -d ' ' -f 1 | sort > ${checktmp2}
    if [ ! -z "${appends}" ]; then
        echo "${appends}" >> ${checktmp1}
        echo "${appends}" >> ${checktmp2}
    fi
    ${checktool} ${checktmp2} | cut -d ' ' -f 1 > ${checkfile}

    wlog "-------------------------- ${checktool} --------------------------"
    wlog "$(cat ${checktmp1})"
    wlog "------------------------------------------------------------"
    rm -f ${checktmp1} ${checktmp2}
}

del_cache() {
    if [ -z "${native}" ]; then
        for prefixname in ${cache_grades}; do
            packcache=$(ls ${ENV_CACHE_DIR}/${prefixname}--${packname}--*--*.tar.gz 2>/dev/null)
            if [ ! -z "${packcache}" ]; then
                rm -f ${packcache}
            fi
        done
    else
        rm -f ${ENV_CACHE_DIR}/${native}--${packname}--*--*.tar.gz
    fi
}

spider_ok() {
    wget --spider -q "$1" >/dev/null 2>&1
}

fetch_cache() {
    local url=$1
    local tmp=${ENV_CACHE_DIR}/${cachefile}.downloading
    rm -f "${tmp}"
    if wget -q "${url}" -O "${tmp}" --no-check-certificate && tar -tzf "${tmp}" >/dev/null 2>&1; then
        del_cache
        rm -rf ${insdir} ${insdir}-flag
        mkdir -p ${ENV_CACHE_DIR}
        mv "${tmp}" "${ENV_CACHE_DIR}/${cachefile}"

        echo -e "\033[32mwget ${url} to ${ENV_CACHE_DIR}/${cachefile}\033[0m"
        wlog "INFO: fetchcmd: wget -q ${url} -O ${ENV_CACHE_DIR}/${cachefile} --no-check-certificate"
        return 0
    fi
    rm -f "${tmp}"
    return 1
}

check_cache() {
    get_checksum check

    if [ -e ${checkfile} ]; then
        cachefile=${cache_prefix}--${packname}--${version}--$(cat ${checkfile}).tar.gz
        wlog "INFO: cachefile: ${cachefile}"

        mirror_url=${ENV_MIRROR_URL}/build-cache/${cachefile}
        artifact_url=
        if [ ! -z "${ENV_ARTIFACT_URL}" ] && [ ! -z "${artifact}" ]; then
            if [ ! -z "${version}" ]; then
                artifact_url=${ENV_ARTIFACT_URL}/${artifact}/${version}/${cachefile}
            else
                artifact_url=${ENV_ARTIFACT_URL}/${artifact}/dev/${cachefile}
            fi
        fi

        if [ -e "${ENV_CACHE_DIR}/${cachefile}" ]; then
            wlog "INFO: cachefile: MATCH"
            echo ${cachefile} > ${matchfile}
        elif [ ! -z "${artifact_url}" ] && spider_ok "${artifact_url}" && fetch_cache "${artifact_url}"; then
            wlog "INFO: cachefile: MATCH"
            echo ${cachefile} > ${matchfile}
        elif [ ! -z "${ENV_MIRROR_URL}" ] && spider_ok "${mirror_url}" && fetch_cache "${mirror_url}"; then
            wlog "INFO: cachefile: MATCH"
            echo ${cachefile} > ${matchfile}
        else
            wlog "INFO: cachefile: UNMATCH, ${ENV_CACHE_DIR}/${cachefile} isn't existed."
        fi
    else
        wlog "INFO: cachefile: UNMATCH, ${checkfile} isn't existed."
    fi
}

pull_cache() {
    if [ ! -e ${insdir} ] || [ ! -e ${insdir}-flag ]; then
        if [ -e ${checkfile} ]; then
            cachefile=${cache_prefix}--${packname}--${version}--$(cat ${checkfile}).tar.gz
            if [ -e "${ENV_CACHE_DIR}/${cachefile}" ]; then
                rm -rf ${insdir} ${insdir}-flag
                mkdir -p ${outdir}
                tar -xf ${ENV_CACHE_DIR}/${cachefile} -C ${outdir}
                echo > ${insdir}-flag
                wlog "INFO: unpack ${ENV_CACHE_DIR}/${cachefile} to ${outdir}"
                exit 0
            else
                wlog "ERROR: ${package}: cache file (${ENV_CACHE_DIR}/${cachefile}) isn't existed."
                exit 1
            fi
        else
            wlog "ERROR: ${package}: checksum file (${checkfile}) isn't existed."
            exit 1
        fi
    else
        wlog "INFO: pull_cache: ${insdir} is existed, do nothing."
    fi
}

push_cache() {
    if [ ! -d ${insdir} ]; then
        wlog "ERROR: ${package}: install dir (${insdir}) isn't existed."
        exit 1
    fi

    if [ ! -e ${checkfile} ]; then
        get_checksum
        wlog "INFO: push_cache: redo checksum"
        if [ ! -e ${checkfile} ]; then
            wlog "ERROR: ${package}: checksum file (${checkfile}) isn't existed."
            exit 1
        fi
    fi

    cachefile=${cache_prefix}--${packname}--${version}--$(cat ${checkfile}).tar.gz
    wlog "INFO: cachefile: ${cachefile}"

    echo > ${insdir}-flag
    (cd $(dirname ${insdir}) && tar -zcf ${cachefile} $(basename ${insdir})) || exit 1
    del_cache
    mkdir -p ${ENV_CACHE_DIR}
    mv $(dirname ${insdir})/${cachefile} ${ENV_CACHE_DIR} || exit 1
    wlog "INFO: move ${cachefile} to ${ENV_CACHE_DIR}"
}

post_cache() {
    if [ -z "${ENV_ARTIFACT_URL}" ] || [ -z "${artifact}" ]; then
        wlog "ERROR: ${package}: ENV_ARTIFACT_URL or artifact_name are not specified."
        exit 1
    fi

    if [ -e "${forcefile}" ]; then
        wlog "ERROR: ${package}: artifact can not be posted due to force build."
        exit 1
    fi

    if [ ! -e ${checkfile} ]; then
        get_checksum
        wlog "INFO: post_cache: redo checksum"
        if [ ! -e ${checkfile} ]; then
            wlog "ERROR: ${package}: checksum file (${checkfile}) isn't existed."
            exit 1
        fi
    fi

    cachefile=${cache_prefix}--${packname}--${version}--$(cat ${checkfile}).tar.gz
    wlog "INFO: cachefile: ${cachefile}"

    artifact_url=
    if [ ! -z "${version}" ]; then
        artifact_url=${ENV_ARTIFACT_URL}/${artifact}/${version}/${cachefile}
    else
        artifact_url=${ENV_ARTIFACT_URL}/${artifact}/dev/${cachefile}
    fi

    if [ "${ENV_FORCE_POST}" != "y" ]; then
        if spider_ok "${artifact_url}"; then
            wlog "INFO: post_cache: ${artifact_url} was already existed, ignore posting."
            exit 0
        fi
    fi

    artifact_path=${ENV_CACHE_DIR}/${cachefile}
    if [ ! -e ${artifact_path} ]; then
        if [ ! -d ${insdir} ]; then
            wlog "ERROR: ${package}: install dir (${insdir}) isn't existed."
            exit 1
        fi
        echo > ${insdir}-flag
        (cd $(dirname ${insdir}) && tar -zcf ${cachefile} $(basename ${insdir})) || exit 1
        del_cache
        mkdir -p ${ENV_CACHE_DIR}
        mv $(dirname ${insdir})/${cachefile} ${ENV_CACHE_DIR} || exit 1
        wlog "INFO: move ${cachefile} to ${ENV_CACHE_DIR}"
    fi

    tmp_url=${artifact_url}.uploading
    if ! wget -nv --method=PUT --body-file="${artifact_path}" \
        --header="Content-Type: application/octet-stream" \
        -O /dev/null "${tmp_url}"; then
        wlog "ERROR: ${package}: post ${artifact_path} to ${tmp_url} failed."
        exit 1
    fi
    if ! wget -nv --method=MOVE --header="Destination: ${artifact_url}" \
        -O /dev/null "${tmp_url}"; then
        wlog "ERROR: ${package}: publish ${tmp_url} to ${artifact_url} failed."
        exit 1
    fi
    wlog "INFO: post ${artifact_path} to ${artifact_url} successfully."
}

set_force() {
    mkdir -p ${outdir}
    echo "$(date +'%Y-%m-%d.%H:%M:%S.%N') $1" > ${forcefile}
}

unset_force() {
    rm -f ${forcefile}
    rm -rf ${insdir} ${insdir}-flag
    del_cache
}

exec_main() {
    echo_params
    check_env
    case ${method} in
        check) check_cache;;
        pull) pull_cache;;
        push) push_cache;;
        post) post_cache;;
        setforce) set_force;;
        set1force) set_force once;;
        unsetforce) unset_force;;
        *) exit 1;;
    esac
}

exec_main
