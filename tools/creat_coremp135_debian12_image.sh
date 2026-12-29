#!/bin/bash

set -euo pipefail

[ -d 'build_coremp135_debian12' ] || mkdir -p build_coremp135_debian12/debian-minimal-armhf
export ROOTFS_SIZE="1024M"
./creat_coremp135_buidlroot_image.sh && cp build_coremp135_buidlroot/CoreMP135_buildroot/output/images/sdcard.img build_coremp135_debian12/
[ -f 'build_coremp135_debian12/sdcard.img' ] || { echo "not found sdcard.img" && exit 1; }

LOOP_DEVICE=""
MOUNTED=0
ROOTFS_DIR=""
cleanup() {
    local status=$?
    set +e
    trap - EXIT
    if [ "${MOUNTED:-0}" = "1" ] && [ -n "${ROOTFS_DIR:-}" ]; then
        sudo umount "$ROOTFS_DIR"
    fi
    if [ -n "${LOOP_DEVICE:-}" ]; then
        sudo losetup -d "$LOOP_DEVICE"
    fi
    exit "$status"
}
trap cleanup EXIT

pushd build_coremp135_debian12
ROOTFS_DIR="$PWD/rootfs"
[ -f 'debian-12.1-minimal-armhf-2023-08-22.tar.xz' ] || wget https://rcn-ee.com/rootfs/eewiki/minfs/debian-12.1-minimal-armhf-2023-08-22.tar.xz
[ -f 'debian-12.1-minimal-armhf-2023-08-22.tar.xz' ] || { echo "not found debian-12.1-minimal-armhf-2023-08-22.tar.xz" && exit -1; }
[ -d 'debian-minimal-armhf' ] || mkdir debian-minimal-armhf
tar -xJf debian-12.1-minimal-armhf-2023-08-22.tar.xz -C debian-minimal-armhf

[ -d 'rootfs' ] || mkdir -p rootfs
LOOP_DEVICE="$(sudo losetup --find --show --partscan sdcard.img)"
ROOTFS_PARTITION="${LOOP_DEVICE}p5"
for _ in {1..30}; do
    if [ -e "$ROOTFS_PARTITION" ]; then
        break
    fi
    sleep 1
done
[ -e "$ROOTFS_PARTITION" ] || { echo "not found $ROOTFS_PARTITION" && exit 1; }
sudo mount "$ROOTFS_PARTITION" rootfs
MOUNTED=1

mkdir -p rootfs_overlay ;sudo cp rootfs/boot rootfs_overlay/ -a
mkdir -p rootfs_overlay/usr/lib ;sudo cp rootfs/lib/modules rootfs_overlay/usr/lib/ -a
mkdir -p rootfs_overlay/usr/lib ;sudo cp rootfs/lib/firmware rootfs_overlay/usr/lib/ -a

mkdir -p rootfs_overlay/usr/local/m5stack/bin ;sudo cp rootfs/usr/bin/tiny* rootfs_overlay/usr/local/m5stack/bin/ -a
mkdir -p rootfs_overlay/usr/local/m5stack/bin ;sudo cp rootfs/usr/bin/fbv rootfs_overlay/usr/local/m5stack/bin/ -a

mkdir -p rootfs_overlay/usr/local/m5stack/lib ;sudo cp rootfs/usr/lib/libtinyalsa* rootfs_overlay/usr/local/m5stack/lib/ -a
mkdir -p rootfs_overlay/usr/local/m5stack/lib ;sudo cp rootfs/usr/lib/libpng16* rootfs_overlay/usr/local/m5stack/lib/ -a
mkdir -p rootfs_overlay/usr/local/m5stack/lib ;sudo cp rootfs/usr/lib/libjpeg* rootfs_overlay/usr/local/m5stack/lib/ -a
mkdir -p rootfs_overlay/usr/local/m5stack/lib ;sudo cp rootfs/usr/lib/libgif* rootfs_overlay/usr/local/m5stack/lib/ -a

sudo rm rootfs/* -rf
sudo tar xf debian-minimal-armhf/debian-12.1-minimal-armhf-2023-08-22/armhf-rootfs-debian-bookworm.tar -C rootfs/

sudo cp --preserve=mode,timestamps -r rootfs_overlay/* rootfs/
sudo cp --preserve=mode,timestamps -r ../overlay_debian12/* rootfs/
sudo rm rootfs/etc/systemd/system/multi-user.target.wants/nginx.service
sudo rm rootfs/etc/systemd/system/multi-user.target.wants/networking.service
sudo rm rootfs/etc/systemd/system/network-online.target.wants/networking.service
sudo sed -i '1a 127.0.0.1       CoreMP135' rootfs/etc/hosts

sudo chroot rootfs/ /usr/bin/dpkg -i /var/gdisk_1.0.9-2.1_armhf.deb
sudo chroot rootfs/ /usr/bin/dpkg -i /var/network-manager_1.42.4-1_armhf.deb


sudo sync
sudo umount rootfs
MOUNTED=0
sudo losetup -d "$LOOP_DEVICE"
LOOP_DEVICE=""

date_str=`date +%Y%m%d`
image_name="M5_CoreMP135_debian12_$date_str.img"
mv sdcard.img $image_name

popd
echo "$image_name creat success!"
