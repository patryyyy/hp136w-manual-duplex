Vendored subset of OpenPrinting SpliX (GPL-2.0, see COPYING).

Source: https://github.com/OpenPrinting/splix
Commit: 5e1d28fdf03b27bac2fe01f0f8bdab8be1b8e516

Only the files needed to build the `rastertoqpdl` CUPS filter are kept:
`include/*.h` and `src/*.cpp` except `pstoqpdl.cpp`.

Used by `scripts/install-high-quality-driver.command` together with
`scripts/HP136wHighQuality.ppd` (generated from SpliX's `hp.drv.in`,
model "HP Laser MFP 13x Series", QPDL v3, 1200 dpi).
