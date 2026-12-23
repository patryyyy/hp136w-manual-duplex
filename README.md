# HP Laser MFP 136w macOS 驱动与手动双面

HP Laser MFP 136w 没有自动双面器，macOS 上也只有 AirPrint 驱动：分辨率和双面选项都受限制。这个项目做两件事：

- 用 SpliX 的 `rastertoqpdl` 建一个 QPDL 高质量队列 `HP136wHighQuality`（默认 1200dpi / A4）。
- 提供 `hpduplex` 命令行和虚拟打印机 `HP136wManualDuplex`，用来处理手动双面。

## 安装

需要 macOS 13+、Xcode 命令行工具和 CUPS。

先装高质量队列：

```bash
scripts/install-high-quality-driver.command
# 自动找不到打印机地址时：
scripts/install-high-quality-driver.command --host 192.168.3.209
```

再按需安装虚拟打印机，安装后任何应用的打印对话框里都会出现 `HP136wManualDuplex`：

```bash
scripts/install-virtual-printer.command
```

两个脚本都需要管理员密码。

## 高质量队列

macOS 的 AirPrint 队列（`HP040E3C87F240__HP_Laser_MFP_131_133_135_138_`）只有 300dpi。Windows 驱动走 SPL/QPDL，可以输出 600/1200dpi。`HP136wHighQuality` 用 `socket://<打印机>:9100` 发送 QPDL v3，走的是同一类打印语言。

单面打印时在打印对话框里选 `HP136wHighQuality` 即可；命令行：

```bash
lp -d HP136wHighQuality -o Resolution=600dpi 文件.pdf
```

PPD 里带了 `Duplex` 选项，可以配合支持双面选项的打印对话框使用，或者直接：

```bash
lp -d HP136wHighQuality -o Duplex=DuplexNoTumble 文件.pdf
```

原来的 AirPrint 队列会保留，`HP136wHighQuality` 也只是额外加一个队列。卸载：

```bash
sudo lpadmin -x HP136wHighQuality
sudo rm -f /usr/libexec/cups/filter/rastertoqpdl
```

过滤器来自 `third_party/splix`（OpenPrinting SpliX 子集，GPL-2.0），安装脚本只编译并安装 `rastertoqpdl` 到 `/usr/libexec/cups/filter/`。

## 双面打印

### 按打印机面板按键继续

和 Windows 驱动勾选双面时的行为一样：整份文档作为一个 QPDL 手动双面任务发出，打印机印完第一面后暂停，翻面放回纸盒，再按面板上的开始/复印键继续。

需要：

- 队列是 `HP136wHighQuality`，并且 PPD 里有 `Duplex` 选项；
- 校准结果为：长边 / 背面逆序 / 旋转 180° / 空白开头 / 背面偏移 0。

默认交接方式就是 `printer-button`：

```bash
hpduplex config --set handoff=printer-button
```

单次使用：

```bash
hpduplex print thesis.pdf --handoff printer-button
```

第一次建议先用 2 页样例试一下：

```bash
hpduplex sample --pages 2 --out /tmp/hp136w-2p.pdf
hpduplex print /tmp/hp136w-2p.pdf --handoff printer-button --queue HP136wHighQuality
```

### 在 Mac 上确认（备用）

需要背面偏移微调，或者打印机按键模式不可用时，可以切回 `handoff=mac`。流程是把 PDF 拆成正面和背面两个任务，中间由 Mac 提示翻纸。

用虚拟打印机 `HP136wManualDuplex` 时：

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

命令行测试：

```bash
/usr/local/bin/hpduplex sample --pages 2 --out /tmp/hp136w-2p.pdf
lp -d HP136wManualDuplex /tmp/hp136w-2p.pdf
```

可以用 `--handoff mac` 临时覆盖配置：

```bash
hpduplex print thesis.pdf --handoff mac
```

### 虚拟打印机的实现

```text
App → CUPS 队列 HP136wManualDuplex
        ↓ PDF 直通
backend (/usr/libexec/cups/backend/hpduplex, 以 _lp 运行)
        ↓ 把 PDF 放进 spool 后立即退出
/Users/Shared/HP136wDuplex/spool
        ↓
LaunchAgent (用户) → hpduplex watch
        ↓
正面 → 翻纸 → 背面 → 真机队列
```

CUPS 里的 job 会先显示完成，实际打印由用户 LaunchAgent 接管；同一时间只处理一个任务，后面的任务在 spool 里排队。日志在：

- `~/Library/Logs/HP136wDuplex/watch.log`
- `/Users/Shared/HP136wDuplex/logs/backend.log`

失败或取消的任务会移到 spool 的 `failed/`。卸载：

```bash
scripts/uninstall-virtual-printer.command
```

校准配置会保留；要彻底清除再删 `~/Library/Application Support/HP136wDuplex`。

## 命令行

```bash
swift build -c release

.build/release/hpduplex list
.build/release/hpduplex calibrate           # 打印校准页
.build/release/hpduplex print thesis.pdf    # 按当前交接方式打印
.build/release/hpduplex print thesis.pdf --dry-run --open
```

常用选项：

- `--pages 1-20`：只打印选中的页，按选中顺序配对正反面。
- `--copies 2`：份数，逐份处理。
- `--handoff mac|printer-button`：覆盖配置里的交接方式（默认 `printer-button`）。
- `--offset X,Y`：背面偏移，单位 mm，只在 `mac` 模式生效。
- `--auto-continue 20`：正面完成后自动继续，脚本里可用。

完整说明见 [docs/cli.md](docs/cli.md)。

## 项目结构

```text
Package.swift
Sources/
  DuplexCore/      # PDF 切页/重排/旋转、队列发现、lp 调用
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
  splix/           # OpenPrinting SpliX 子集（GPL-2.0）
```

## 已知限制

- 这台机器只有手动双面，中途需要翻纸并按确认键。
- 默认只按 A4 处理；虚拟队列里改纸张大小不会改变真机纸张。
- 多份会逐份处理，每份都要翻一次纸。
- 混合纸张尺寸或方向没有特殊处理。
- 只支持 macOS（PDFKit + CUPS `lp`）。
- 虚拟打印机依赖用户登录后的 LaunchAgent，未登录时任务会留在 spool。
- 1200dpi 比 AirPrint 的 300dpi 慢；不安装高质量队列时仍可用 AirPrint 队列做两遍打印。

## 许可证

本项目自己的代码和脚本使用 MIT + NO CLAUDE License（MITNC-1.0），见 [LICENSE](LICENSE)。

`third_party/splix/` 是 OpenPrinting SpliX 的子集，遵循 GPL-2.0，许可证文本在 `third_party/splix/COPYING`。由 SpliX 的 `hp.drv.in` 生成的 `scripts/HP136wHighQuality.ppd` 也按 GPL-2.0 分发。
