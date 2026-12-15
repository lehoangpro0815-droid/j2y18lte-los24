# Những gì đã đổi so với device tree 19.1

Base: `msm8917-dev/android_device_samsung_j2y18lte` + `msm8917-common` nhánh
`lineage-19.1`, fork `youheng7185` (bản có camera bring-up).

Mẫu để biết "một device tree armv7 non-Treble trông thế nào ở 24.0":
`rINanDO/android_device_samsung_galaxys2-common` nhánh `lineage-24.0`, so với
nhánh `lineage-21.0` của chính nó.

## Đã sửa

| File | Thay đổi | Vì sao / nguồn |
|---|---|---|
| `j2y18lte/BoardConfig.mk` | `TARGET_LD_SHIM_LIBS` → `SHIM_LIBS` | bionic 15 bỏ biến này; danh sách giờ đưa qua soong. Mẫu: `galaxys2-common` 24.0 |
| `msm8917-common/BoardConfigCommon.mk` | `SHIM_LIBS += ...` + `soong_config_set(bionic, ld_shim_libs, ...)` nối bằng `:` | patch `bionic/0003-linker-Add-support-for-dynamic-SHIM-libraries` đọc biến soong; linker tách theo `:`, nên phải join |
| nt | `TARGET_USES_64_BIT_BINDER := false` | kernel máy là **armv7l 32-bit** (`uname -m`), `/dev/binder` là char device, không binderfs. Bản 19.1 để `true` là sai với máy này |
| nt | `AB_OTA_UPDATER := false` | máy dùng OTA block-based, không A/B. Mẫu: S2 24.0 |
| nt | bỏ `TARGET_FLATTEN_APEX` | flattened APEX đã bị AOSP xoá; hệ thống dùng `/system/apex` |
| nt | bỏ `TARGET_USES_HWC2`, `TARGET_USES_GRALLOC1`, `TARGET_USES_C2D_COMPOSITION` | các biến này không còn tồn tại (HWC2/gralloc là mặc định từ Android 9) |
| nt | bỏ `TARGET_USES_MEDIA_EXTENSIONS` | đã bị xoá khỏi build system |
| nt | bỏ `BOARD_VNDK_VERSION := current` | máy không Treble, không phân vùng vendor; patch `build_soong: Disable treble` cũng tắt đường này |
| `msm8917-common/msm8917.mk` | `android.hardware.usb@1.0-service.basic` → `@1.3-service.basic` | 1.0 bị xoá khỏi 24.0. Mẫu: S2 24.0 |

## Chưa sửa — sẽ lộ ra ở lần build đầu

| Vấn đề | Ghi chú |
|---|---|
| `android.hardware.health@2.1-*` | Android 17 dùng health AIDL; 2.1 HIDL có thể đã bị bỏ |
| `android.hardware.power@1.2.vendor` | S2 phải thêm `power.smdk4210` riêng; máy này là Qualcomm nên có thể dùng `power.qcom` |
| Audio HAL 7.1.1 | Android 17 bỏ audio HAL kiểu cũ → nhiều khả năng phải viết HAL AIDL hoặc port từ 18.1 (mà 18.1 cũng là HIDL 2.0…) |
| Camera HAL1 | sepolicy đã bật lại, nhưng `camera.msm8917` blob phụ thuộc kgsl/ion 3.18 — phải thử |
| `TARGET_SEC_FP_HAL_VARIANT := bauth` | máy **không có vân tay**; dọn khi build |
| `hardware/qcom/...` (nếu thiếu) | tree 19.1 dựa vào các repo CAF trong manifest LOS 19.1; LOS 24 không còn → thêm vào `local_manifests/` nếu build báo thiếu |
| `TARGET_RELEASETOOLS_EXTENSIONS` | S2 đổi sang `$(DEVICE_PATH)`; kiểm tra khi `mka bacon` |

## Việc phải làm bằng máy thật (không làm được bằng suy luận)

1. Build lần 1 → danh sách lỗi thật.
2. Cắt bớt `patches/repos.map`: bỏ nhóm nào không cần cho kernel 3.18
   (S2 dùng 3.0, mình 3.18 nên nhiều patch eBPF/`memfd` không cần).
3. Thử boot, đọc `dmesg`/`logcat`, sửa từng lớp: display → touch → audio → RIL.
