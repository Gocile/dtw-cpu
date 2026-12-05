# Basys3 日历换算

目标器件为 XC7A35T-1CPG236C，板载时钟为 100 MHz。CPU 从指令 ROM 运行 `func/calendar.mif` 中的程序。

## 使用开发板

1. 用数据线连接 Basys3 的 PROG 接口，打开开发板电源。
2. 在 Vivado Hardware Manager 中依次选择 Open Target、Auto Connect、Program Device，选取 `build-basys3/basys3_calendar.bit`。
3. 用 SW15、SW14、SW13 设置起始星期，权重依次为 4、2、1。星期一到星期日分别为 1 到 7。SW12 到 SW0 设置经过的天数，SW0 是最低位，范围为 0 到 8191。
4. 设置稳定约 10.5 ms 后，CPU 自动重新运行。最右一位数码管显示星期 1 到 7，起始星期为 0 时显示横杠。

| 起始星期 | 天数 | 应拨到 ON 的开关（其余均为 OFF） | 最右位 |
|---|---:|---|---:|
| 星期五 | 3 | SW15、SW13、SW1、SW0 | 1 |
| 星期日 | 1 | SW15、SW14、SW13、SW0 | 1 |
| 星期三 | 0 | SW14、SW13 | 3 |
| 星期一 | 7 | SW13、SW2、SW1、SW0 | 1 |

## 重建和复测

在工程根目录打开 Vivado 2023.2 Tcl Console，运行 `source basys3/build.tcl`。也可在已配置 Vivado 环境的命令行运行 `vivado -mode batch -source basys3/build.tcl`。时序、资源、布线、DRC 报告和位流输出到 `build-basys3`。Windows 下运行工程根目录的 `run-vivado.ps1` 可复测 CPU、日历算法以及完整的拨码到显示路径。

板级顶层把地址 0、4、8 分别映射到天数、起始星期和结果。原仿真 SoC 的通用数据 RAM 和外设仍由 `soc_lite_top` 提供。开关经两级同步和整个输入字的稳定判定后一次性采样，计算途中改动输入会触发新一轮计算。CPU 写入地址 8 后更新显示。

时序约束使用单个 10 ns 时钟。异步拨码至第一级同步触发器、人眼观察的显示端口属于异步接口。第一级至第二级以及 CPU 内部的寄存器路径均按 100 MHz 分析。引脚取自 Digilent 的 [Basys-3-Master.xdc](https://github.com/Digilent/digilent-xdc/blob/master/Basys-3-Master.xdc)。
