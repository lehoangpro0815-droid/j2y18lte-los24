# Nguồn & tác giả

Mọi thành phần bên dưới do người khác viết; repo này chỉ port, ghép và ghi lại
xuất xứ. Không có file nhị phân độc quyền nào (blob Samsung/Qualcomm) trong repo.

## Device tree gốc (base của port)

| Tác giả / nguồn | Dùng cho |
|---|---|
| [`msm8917-dev/android_device_samsung_j2y18lte`](https://github.com/msm8917-dev/android_device_samsung_j2y18lte) (`lineage-19.1`) | device tree gốc của máy |
| [`msm8917-dev/android_device_samsung_msm8917-common`](https://github.com/msm8917-dev/android_device_samsung_msm8917-common) | phần dùng chung msm8917 |
| [`youheng7185/android_device_samsung_j2y18lte-1`](https://github.com/youheng7185/android_device_samsung_j2y18lte-1) | bản fork có bring-up camera (`CAMERA_BRINGUP_PROGRESS.md`) |

## Kernel

| Tác giả / nguồn | Dùng cho |
|---|---|
| [`youheng7185/android_kernel_samsung_msm8917_camera`](https://github.com/youheng7185/android_kernel_samsung_msm8917_camera) (`lineage-19.1`) | kernel 3.18.120 armv7 + `j2y18lte_defconfig`, build bằng GCC 4.9 |

## Patch khung (framework)

| Tác giả / nguồn | Dùng cho |
|---|---|
| [`rINanDO/galaxys2-patches`](https://github.com/rINanDO/galaxys2-patches) `LOS-24.0/`, HEAD `0fe9c2d7` (2026-12-14) | 173 patch dạy Android 17 chấp nhận kernel đời cũ / HAL 7.1.1 / không Treble. Mỗi patch giữ nguyên tác giả, commit message và `Signed-off-by` |
| [`rINanDO/android_device_samsung_galaxys2-common`](https://github.com/rINanDO/android_device_samsung_galaxys2-common) `lineage-24.0` | mẫu tham chiếu cho device tree 24.0 non-Treble (không dùng mã nguồn) |

## LineageOS / AOSP

| Nguồn | Dùng cho |
|---|---|
| [`LineageOS/android`](https://github.com/LineageOS/android) `lineage-24.0` | manifest + toàn bộ mã nguồn Android 17 |
| [`LineageOS/android_hardware_samsung`](https://github.com/LineageOS/android_hardware_samsung) `lineage-24.0` | HAL Samsung (macloader, sensors, touch) |
| [`LineageOS/android_packages_resources_devicesettings`](https://github.com/LineageOS/android_packages_resources_devicesettings) `lineage-24.0` | DeviceSettings |
| [`LineageOS/android_prebuilts_gcc_linux-x86_arm_arm-linux-androideabi-4.9`](https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_arm_arm-linux-androideabi-4.9) | toolchain GCC 4.9 cho kernel 3.18 |
| [`LineageOS/android_hardware_qcom_media`](https://github.com/LineageOS/android_hardware_qcom_media) nhánh `lineage-24.0-caf-msm8953` | HAL venc/vdec msm8953; `patches/hardware_qcom_media/` là bản vá tương thích UAPI Samsung 3.18 của repo port này |
| [`LineageOS/android_hardware_qcom-caf_common`](https://github.com/LineageOS/android_hardware_qcom-caf_common) `lineage-24.0` | memtrack HAL; `patches/hardware_qcom_common/` sửa format `%ld` cho armv7 |

## Blobs (không phân phối)

Vendor image của SM-J250F/G là tài sản của Samsung/Qualcomm. Repo này **không**
chứa và không phát hành chúng; `setup.sh` chỉ in lệnh để người dùng tự trích từ
máy của mình (`extract-files.sh`).

## Giấy phép

Device tree, script và tài liệu trong repo này: Apache-2.0 (kế thừa từ device
tree LineageOS gốc). Patch trong `patches/` giữ giấy phép và tác giả gốc của
từng commit.
