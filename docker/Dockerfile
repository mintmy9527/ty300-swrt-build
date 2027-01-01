# x86_64 Build Environment for SWRT-dev/asuswrt-bcm (src-rt-5.02axhnd.675x, Linux 4.1.52)
FROM --platform=linux/amd64 ubuntu:20.04

ENV DEBIAN_FRONTEND=noninteractive

RUN dpkg --add-architecture i386 && apt-get update && apt-get install -y \
    autoconf automake bash bc binutils bison bzip2 cpio flex g++ gawk gcc \
    gettext git gperf intltool libelf-dev libffi-dev libglib2.0-dev \
    libncurses5-dev libproxy-dev libssl-dev libtool libxml-parser-perl \
    liblzo2-dev uuid-dev zlib1g-dev make mtd-utils patch perl pkg-config \
    python2 python3 rsync sed squashfs-tools sudo tar texinfo unzip wget \
    xz-utils libc6:i386 libstdc++6:i386 zlib1g:i386 lib32z1 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /workspace
