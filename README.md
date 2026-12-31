boot fail

I downloaded it, patched it, and re-uploaded it
link https://github.com/lehoangpro0815-droid/j2y18lte-los24/releases/tag/los24-armv7-system-20261230
# j2y18lte — LineageOS 24.0 (Android 17), armv7, no vendor partition

Port of **LineageOS 24.0 / Android 17** to the **Samsung Galaxy J2 Pro 2018**
(`SM-J250F/G`, `j2y18lte`, Qualcomm MSM8917 / Snapdragon 425), using the
**stock Samsung 3.18.120 kernel** and the **Android 7.1.1 blobs that are
already on the phone** — the same approach the Galaxy S2 (i9100) port uses to
run Android 17 on a 3.0 kernel.

> **Status: khung port (chưa build).** Device tree, manifest, 173 patch khung và
> script đã xong; chưa biên dịch lần nào vì cần máy ≥150 GiB trống (AOSP 24.0
> cần ~200 GiB). Xem [PORTING.md](PORTING.md) để biết chính xác cái gì đã đổi.

## Điểm xuất phát (đo trên máy thật, không phải giả định)

| | Giá trị |
|---|---|
| `uname -m` / `uname -r` | `armv7l` / `3.18.120-PryoKernel` → **kernel 32-bit**, không phải arm64 |
| `ro.product.cpu.abilist` | `armeabi-v7a,armeabi` (không có `abilist64`) |
| `/dev/binder` | char device `10,58`, **không có binderfs** |
| Phân vùng | **không có vendor**; bản 18.1 đang chạy có `/vendor → /system/vendor` |
| Blobs | Samsung 7.1.1, `ro.vndk.version=30`, chỉ 32-bit (`armeabi-v7a`) |
| system | 3.514.826.752 B (858.112 block) — vừa khít p45 |

Vì kernel là 32-bit nên `TARGET_USES_64_BIT_BINDER` phải là **false** (device
tree 19.1 để `true` — sai với máy này) và kernel giữ nguyên GCC, không clang.

## Cách hoạt động

```
LineageOS 24.0 (Android 17)
├── userspace armv7 (armeabi-v7a)          ← giống bản 18.1 đang chạy
├── kernel 3.18.120 armv7 (GCC 4.9)        ← giữ nguyên, không port kernel mới
├── blobs Samsung 7.1.1 (32-bit)           ← giữ nguyên trong /system/vendor
└── 173 patch khung                        ← dạy framework 24.0 chấp nhận máy cũ
```

Không Treble, không VNDK, không phân vùng vendor, không APEX nén.

## Dùng

```bash
./setup.sh [thư-mục-nguồn]     # repo init/sync + link device tree + áp patch
./build.sh [thư-mục-nguồn]     # breakfast + mka bacon
```

`setup.sh` từ chối chạy nếu ổ đĩa còn dưới 150 GiB. Blobs **không** nằm trong
repo: `setup.sh` in ra lệnh `extract-files.sh` để lấy từ máy đang cắm adb.

## Máy build

| | |
|---|---|
| Đĩa | **≥ 300 GiB** (source ~45 GiB shallow + `out` ~50–80 GiB) |
| RAM | 16 GiB khuyến nghị (8 GiB vẫn build được, chậm) |
| CPU | 8–16 vCPU, build 4–10 giờ |
| HĐH | Ubuntu 22.04/24.04 x86_64 |

GitHub Actions free **không đủ** (86 GiB trống): workflow trong
`.github/workflows/build.yml` có bước kiểm tra đĩa và sẽ dừng ngay thay vì
sync 45 GiB rồi chết giữa đường.

## Rủi ro đã biết

- **Camera**: HAL1 legacy; patch sepolicy đã bật lại, nhưng chưa ai chứng minh
  camera blob 7.1.1 chạy trên Android 17 — rủi ro cao.
- **RIL**: `hardware/ril` + shim giữ đường cũ; gọi/SMS/data là ẩn số lớn nhất.
- **Graphics**: kgsl 3.18 + blob 7.1.1 — giữ nguyên kernel nên khớp ABI, nhưng
  HWC/gralloc của Android 17 khắt khe hơn.
- **Audio**: HAL 7.1.1; Android 17 đã bỏ HAL audio kiểu cũ, sẽ phải xem lại.
- Lần build đầu **sẽ** lộ thêm vài chục lỗi; đây là bring-up, không phải đóng gói.

## Nguồn & tác giả

Xem [CREDITS.md](CREDITS.md). Không có blob Samsung/Qualcomm nào trong repo này.
