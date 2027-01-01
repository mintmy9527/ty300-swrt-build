# 天邑 TY-300 SWRT 固件构造工程脚手架（`SWRT-dev/asuswrt-bcm`）

> **安全红线**：本工程中所有涉及单机硬件差异的参数（Board ID、MTD/UBI 偏移、SF2 网口顺序、LED/按键 GPIO、原厂 `/etc/wlan` 校准文件、BCM43217 `wl.ko` 确认）均显式标注为 `TODO_FROM_DUMP`。**在完成实机只读采集或原厂 `V1.0.1` `.w` 解包并替换全部 `TODO_FROM_DUMP` 前，切勿将生成的镜像刷入真机！**

## 目录说明
- `patches/`：基于 `SWRT-dev/asuswrt-bcm` (`master`, `release/src-rt-5.02axhnd.675x`) 的板级适配补丁与模板
  - `01-target-mak-ty300.patch`：`release/src-rt/target.mak` 新增 `TY300` 目标（基于 `HND-963178_BASE`，按 256MB RAM / 128MB NAND / 无 USB / 无 160MHz 裁剪）
  - `02-model-ty300.patch`：`model.h` / `model.c` 注册 `SWRT_MODEL_TY300`
  - `03-defaults-ty300.patch`：`defaults.c` 适配频段反转（`wl0`=2.4G BCM43217 11n，`wl1`=5G BCM6750 11ax 80MHz）及默认键/灯占位
  - `04-boardparms-63178-ty300.c.template`：`shared/opensource/boardparms/bcm963xx/boardparms_63178.c` 板级参数模板（片内 5×GPHY `port_map=0x1f`）
  - `05-kernel-netfilter-tproxy-tun.config.fragment`：内核开启 TUN、TPROXY、策略路由（PBR）配置片段
- `overlay/etc/wlan/`：用于放置从原厂 `V1.0.1` 提取的 `bcm43217_map.bin` / `bcm43217_vars.bin` 等射频校准文件
- `docker/`：x86_64 Ubuntu 20.04 编译镜像与一键构建脚本（解决当前 `aarch64` 宿主机无法运行 Broadcom x86_64 工具链的问题）
- `.github/workflows/build-ty300-swrt.yml`：GitHub Actions 云端 x86_64 自动构建工作流
- `scripts/backfill_from_dump.py`：解析实机只读采集包（`ty300_bsp_ro_dump.tar.gz`）并自动生成 `TODO_FROM_DUMP` 回填清单

## 标准构造流程
1. **备份与采集**：编程器备份 `W25N01GVZEIR` 128MB 全片；在设备端运行 `collect_ty300_readonly.sh` 获取脱敏采集包，或解包原厂 `ty300.w`。
2. **回填参数**：运行 `python3 scripts/backfill_from_dump.py /path/to/ty300_bsp_ro_dump.tar.gz`，按报告替换 `patches/` 中的 `TODO_FROM_DUMP`，并将原厂 `/etc/wlan/*` 放入 `overlay/etc/wlan/`。
3. **验证 BCM43217 驱动**：`docker/build_ty300.sh` 会在编译前自动扫描 `impl69` 预编译 `wl` 二进制是否包含 `43217/43a9/a8db`；若缺失则中止并提示替换为原厂或 Archer AX10 v1 GPL 的 `wl.ko`。
4. **x86_64 编译**：在 x86_64 Linux 主机执行 Docker 构建，或推送至 GitHub 触发 Actions 工作流。
