# HP Laser MFP 136w 手动双面打印

把一台没有自动双面器的 HP Laser MFP 136w，在 macOS 上做成“手动双面”：

1. 打印奇数页（正面）
2. 提示翻纸、放回
3. 打印偶数页（背面，顺序/旋转按校准结果）

双面流程本身不依赖 HP 厂商软件；本质是把同一个 PDF 分成两次 `lp` 任务。
默认的 Mac 打印机队列走 AirPrint（URF/PCLm 固定 300dpi），所以清晰度不如 Windows
上的 HP SPL 驱动；项目附带一个可选的高质量队列（SpliX QPDL 1200dpi），见下文。

## 清晰度：为什么 Windows 更清楚，怎么解决

- Windows 有线连接时，HP 驱动走 **SPL/QPDL**，可以输出 600/1200dpi。
- macOS 的 AirPrint 队列（`HP040E3C87F240__HP_Laser_MFP_131_133_135_138_`）由打印机宣告
  `printer-resolution-supported=300dpi`、`urf-supported=RS300`，只能拿到 300dpi 光栅，
  文字边缘自然不如 600/1200dpi 锐利。
- 解决方式：新增一个 **`HP136wHighQuality`** 队列，使用 SpliX 的 `rastertoqpdl`
  过滤器把 CUPS 光栅编码成 **QPDL v3（默认 1200dpi / A4）**，通过 `socket://<打印机>:9100`
  发给打印机。这和 Windows 驱动使用的是同一类打印语言。

安装高质量队列（需要管理员密码一次）：

```bash
scripts/install-high-quality-driver.command
# 自动找不到打印机地址时手动指定：
scripts/install-high-quality-driver.command --host 192.168.3.209
```

安装后：

- 虚拟打印机 `HP136wManualDuplex` 会自动改用 `HP136wHighQuality` 打印（安装脚本会更新
  `hpduplex` 配置里的默认队列）。
- 在应用里直接单面打印时，打印对话框里选择 **`HP136wHighQuality`** 即可获得 1200dpi。
- 原来的 AirPrint 队列会保留作为备用；`HP136wHighQuality` 也支持在打印对话框或
  `lp -o Resolution=600dpi` 切回 600dpi（速度更快）。

卸载高质量队列：

```bash
sudo lpadmin -x HP136wHighQuality
sudo rm -f /usr/libexec/cups/filter/rastertoqpdl
```

> 高质量队列的过滤器来自 `third_party/splix`（OpenPrinting SpliX，GPLv2），只安装到
> `/usr/libexec/cups/filter/rastertoqpdl`，不修改系统自带的 AirPrint 队列。

## 日常使用：虚拟打印机

安装（需要管理员密码一次）：

```bash
scripts/install-virtual-printer.command
```

之后在**任何应用**的打印对话框里选择 **`HP136wManualDuplex`**：

```text
应用 → ⌘P → 选择 HP136wManualDuplex → 打印
        ↓
正面页从 136w 出来
        ↓
屏幕弹出“翻面后继续”对话框
        ↓
沿长边整体翻面、放回纸盒、点“继续”
        ↓
背面页打印完成
```

也可以命令行测试：

```bash
/usr/local/bin/hpduplex sample --pages 2 --out /tmp/hp136w-2p.pdf
lp -d HP136wManualDuplex /tmp/hp136w-2p.pdf
```

### 架构

```text
App → CUPS 队列 HP136wManualDuplex
        ↓ PDF 直通
backend (/usr/libexec/cups/backend/hpduplex, 以 _lp 运行)
        ↓ 只把 PDF 放进 spool，立即退出
/Users/Shared/HP136wDuplex/spool
        ↓
LaunchAgent (用户) → hpduplex watch
        ↓
正面 → 对话框 → 翻纸 → 背面 → 真机队列
```

- 虚拟队列的 job 会先显示完成，实际打印由用户 LaunchAgent 接管；
  打印后请等对话框/页面，不要连续发多个任务。
- 同一时间只处理一个任务；后面的任务在 spool 里排队。
- 日志：
  - `~/Library/Logs/HP136wDuplex/watch.log`
  - `/Users/Shared/HP136wDuplex/logs/backend.log`
- 失败/取消的任务会移到 spool 的 `failed/`。

卸载：

```bash
scripts/uninstall-virtual-printer.command
```

校准配置会保留；要彻底清除再删 `~/Library/Application Support/HP136wDuplex`。

## 直接打印 PDF（CLI）

```bash
swift build -c release

.build/release/hpduplex list
.build/release/hpduplex calibrate           # 重新校准（3–6 张纸）
.build/release/hpduplex print thesis.pdf    # 正面 → 翻纸 → 背面
.build/release/hpduplex print thesis.pdf --dry-run --open
```

## 项目结构

```text
Package.swift
Sources/
  DuplexCore/      # PDF 切页/重排/烤入旋转、队列发现、lp 封装
  hpduplex/        # CLI：print / preview / calibrate / config / watch
Tests/
  DuplexCoreTests/
docs/
  cli.md           # CLI 与校准说明
  research.md
scripts/
  install-high-quality-driver.command   # 1200dpi QPDL 高质量队列
  install-virtual-printer.command
  uninstall-virtual-printer.command
  hpduplex-backend
  HP136wHighQuality.ppd                 # SpliX QPDL PPD（A4/1200dpi）
  HP136wManualDuplex.ppd
  calibrate.command
  rotation-test.command
third_party/
  splix/           # OpenPrinting SpliX 子集（GPLv2），编译 rastertoqpdl
```

## 已知限制

- 这是“两遍打印”，不是自动双面；中途必须有人翻纸
- 只支持 A4；虚拟队列里选 Letter 等不会改变真机纸张
- 多份会逐份处理，每份翻一次
- 混合纸张尺寸/方向暂不特殊处理
- 背面 1–3 mm 偏移可用 `--offset` 手动微调
- 只支持 macOS（PDFKit + CUPS `lp`）
- 虚拟打印机依赖用户登录后的 LaunchAgent；未登录时任务会留在 spool
- 高质量队列需要安装 `rastertoqpdl`（`third_party/splix`，GPLv2）；1200dpi 比 AirPrint 300dpi 慢
- 不安装高质量队列时，仍走原 AirPrint 队列（300dpi）