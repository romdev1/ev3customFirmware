FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

# Enable i386 runtime so the original 32-bit CodeSourcery 2009q1-203 (GCC 4.3.3)
# cross-compiler runs natively, matching LEGO EV3's glibc 2.8 & ARMv5 EABI target.
RUN dpkg --add-architecture i386 && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        git \
        gcc \
        libc6-dev \
        python3 \
        bzip2 \
        tar \
        make \
        perl \
        file \
        util-linux \
        libc6:i386 \
        libstdc++6:i386 \
        zlib1g:i386 \
        libbluetooth-dev \
        libdbus-1-dev \
        libusb-1.0-0-dev && \
    rm -rf /var/lib/apt/lists/*

# Install exact LEGO EV3 toolchain: Sourcery G++ Lite 2009q1-203 (GCC 4.3.3, glibc 2.8)
ARG TOOLCHAIN_URL="https://raw.githubusercontent.com/RunningFruits/arm-none-linux-gnueabi-gcc-files/master/arm-2009q1-203-arm-none-linux-gnueabi-i686-pc-linux-gnu.tar.bz2"
ARG TOOLCHAIN_FALLBACK="https://people.freebsd.org/~danfe/arm-none-linux-gnueabi-gcc-files/arm-2009q1-203-arm-none-linux-gnueabi-i686-pc-linux-gnu.tar.bz2"

RUN mkdir -p /opt/arm-2009q1 && \
    (curl -fSL "$TOOLCHAIN_URL" -o /tmp/toolchain.tar.bz2 || curl -fSL "$TOOLCHAIN_FALLBACK" -o /tmp/toolchain.tar.bz2) && \
    tar -xjf /tmp/toolchain.tar.bz2 -C /opt/arm-2009q1 --strip-components=1 && \
    rm -f /tmp/toolchain.tar.bz2

# Copy architecture-independent headers (bluetooth, dbus, libusb) into a clean
# EV3 include directory and provide 32-bit little-endian dbus-arch-deps.h for ARMv5
RUN mkdir -p /opt/ev3-include && \
    cp -r /usr/include/bluetooth /opt/ev3-include/ && \
    cp -r /usr/include/dbus-1.0/dbus /opt/ev3-include/ && \
    cp -r /usr/include/libusb-1.0 /opt/ev3-include/ && \
    cp /usr/lib/x86_64-linux-gnu/dbus-1.0/include/dbus/dbus-arch-deps.h /opt/ev3-include/dbus/dbus-arch-deps.h && \
    sed -i 's/typedef long dbus_int64_t;/typedef long long dbus_int64_t;/' /opt/ev3-include/dbus/dbus-arch-deps.h && \
    sed -i 's/typedef unsigned long dbus_uint64_t;/typedef unsigned long long dbus_uint64_t;/' /opt/ev3-include/dbus/dbus-arch-deps.h && \
    sed -i 's/#define DBUS_INT64_CONSTANT(val)  (val##L)/#define DBUS_INT64_CONSTANT(val)  (val##LL)/' /opt/ev3-include/dbus/dbus-arch-deps.h && \
    sed -i 's/#define DBUS_UINT64_CONSTANT(val) (val##UL)/#define DBUS_UINT64_CONSTANT(val) (val##ULL)/' /opt/ev3-include/dbus/dbus-arch-deps.h && \
    sed -i 's/#define DBUS_INT64_MODIFIER "l"/#define DBUS_INT64_MODIFIER "ll"/' /opt/ev3-include/dbus/dbus-arch-deps.h

ENV PATH="/opt/arm-2009q1/bin:${PATH}"
ENV CROSS_COMPILE="arm-none-linux-gnueabi-"
ENV EV3_EXTRA_INC="/opt/ev3-include"
ENV EV3_KERNEL="/opt/ev3-kernel"

# Prepare the EV3 Linux 2.6.33-rc4 kernel headers/scripts and extract exact Module.symvers
# from the prebuilt 1.10E uImage so out-of-tree kernel modules (e.g. d_iic.ko) build with
# 100% matching vermagic and CONFIG_MODVERSIONS CRCs.
COPY lms2012/open_first/LEGOBoard.config /tmp/LEGOBoard.config
COPY lms2012/open_first/uImage /tmp/uImage
COPY lms2012/open_first/scripts/extract_symvers.py /tmp/extract_symvers.py

RUN git clone --depth 1 --filter=blob:none --sparse https://github.com/mindboards/ev3sources.git /tmp/ev3k && \
    cd /tmp/ev3k && \
    git sparse-checkout set extra/linux-03.20.00.13 && \
    mv /tmp/ev3k/extra/linux-03.20.00.13 /opt/ev3-kernel && \
    rm -rf /tmp/ev3k && \
    cp /tmp/LEGOBoard.config /opt/ev3-kernel/.config && \
    cd /opt/ev3-kernel && \
    yes "" | make ARCH=arm CROSS_COMPILE=arm-none-linux-gnueabi- oldconfig && \
    make ARCH=arm CROSS_COMPILE=arm-none-linux-gnueabi- modules_prepare && \
    python3 /tmp/extract_symvers.py /tmp/uImage /opt/ev3-kernel/Module.symvers && \
    rm -f /tmp/LEGOBoard.config /tmp/uImage /tmp/extract_symvers.py

# Helper entrypoint that stages sources into Linux tmpfs/ext4 (/tmp/src) so the
# 32-bit CodeSourcery 2009q1 compiler and tar/mkfs.cramfs work seamlessly even
# when /workspace is a Windows/macOS host bind mount (64-bit inodes / no symlinks).
RUN printf '#!/bin/sh\n\
set -e\n\
TARGET="${*:-all}"\n\
rm -rf /tmp/src\n\
cp -r /workspace/lms2012 /tmp/src\n\
cd /tmp/src\n\
make -B $TARGET\n\
cp -f lms2012/Linux_AM1808/lms2012 /workspace/lms2012/lms2012/Linux_AM1808/lms2012\n\
cp -f lms2012/Linux_AM1808/sys/lms2012 /workspace/lms2012/lms2012/Linux_AM1808/sys/lms2012\n\
cp -f lms2012/Linux_AM1808/sys/uf2d /workspace/lms2012/lms2012/Linux_AM1808/sys/uf2d\n\
cp -f lms2012/Linux_AM1808/sys/lib/*.so /workspace/lms2012/lms2012/Linux_AM1808/sys/lib/\n\
if [ -f lms2012/Linux_AM1808/sys/mod/d_iic.ko ]; then\n\
  cp -f lms2012/Linux_AM1808/sys/mod/d_iic.ko /workspace/lms2012/lms2012/Linux_AM1808/sys/mod/d_iic.ko\n\
fi\n\
if [ -f open_first/EV3-1.10E-custom.bin ]; then\n\
  cp -f open_first/EV3-1.10E-custom.bin /workspace/lms2012/open_first/EV3-1.10E-custom.bin\n\
fi\n\
' > /usr/local/bin/ev3-build && chmod +x /usr/local/bin/ev3-build

WORKDIR /workspace/lms2012

ENTRYPOINT ["/usr/local/bin/ev3-build"]
CMD ["all"]
