`timescale 1ns / 1ps
module tb_calendar;
    reg clk = 0;
    reg resetn = 0;
    always #5 clk = ~clk;

    soc_lite_top dut(
        .clk(clk), .resetn(resetn), .switch_1(8'hff), .btn_key_row(4'b0),
        .btn_step(2'b11), .led(), .led_rg0(), .led_rg1(), .num_csn(), .num_a_g(),
        .num_data(), .btn_key_col(), .debug_wb_pc(), .debug_wb_rf_wen(),
        .debug_wb_rf_wnum(), .debug_wb_rf_wdata(), .open_trace()
    );

    integer cases_run = 0;
    integer clocks_in_instruction = 0;
    // 用 SoC 端口观测提交间隔，也能发现同一次 sw 连续两拍写内存。
    always @(posedge clk) begin
        if (!dut.cpu_resetn) clocks_in_instruction = 0;
        else begin
            clocks_in_instruction = clocks_in_instruction + 1;
            if (dut.debug_wb_pc != 0) begin
                if (clocks_in_instruction != (dut.cpu_inst_rdata[31:26] == 6'h23 ? 6 : 4))
                    $fatal(1, "Wrong cycle count at PC %h: %0d", dut.debug_wb_pc, clocks_in_instruction);
                clocks_in_instruction = 0;
            end
        end
    end

    task automatic check_day(input logic [31:0] days, input int unsigned start_day);
        logic [31:0] expected_day;
        integer cycles;
        begin
            expected_day = ((days % 7) + start_day - 1) % 7 + 1;
            @(negedge clk);
            resetn = 0;
            repeat (4) @(negedge clk);
            dut.data_ram.async_ram2.ram[0] = days;
            dut.data_ram.async_ram2.ram[1] = start_day;
            dut.data_ram.async_ram2.ram[2] = 32'hdeadbeef;
            resetn = 1;
            cycles = 0;
            do begin
                @(posedge clk);
                cycles = cycles + 1;
                if (cycles > 2500) $fatal(1, "Timeout: start=%0d days=%0d", start_day, days);
            end while (dut.cpu_data_we !== 1'b1);

            if (dut.cpu_data_addr !== 32'd8 || dut.cpu_data_wdata !== expected_day)
                $fatal(1, "start=%0d days=%0d: store [%h]=%h, expected [8]=%0d",
                       start_day, days, dut.cpu_data_addr, dut.cpu_data_wdata, expected_day);
            @(negedge clk);
            if (dut.data_ram.async_ram2.ram[2] !== expected_day)
                $fatal(1, "Calendar result did not reach data RAM");
            repeat (8) begin
                @(posedge clk);
                if (dut.cpu_data_we !== 1'b0) $fatal(1, "Unexpected second store");
            end
            cases_run = cases_run + 1;
        end
    endtask

    initial begin
        // SoC 在 0 时刻载入 指令回归镜像，复位期间再装入本实验的程序。
        #1;
        $readmemb("func/calendar.mif", dut.inst_ram.async_ram1.ram, 0, 25);
        for (int unsigned weekday = 1; weekday <= 7; weekday++) begin
            for (int unsigned days = 0; days <= 8; days++) check_day(days, weekday);
            check_day(32'd365, weekday);
            check_day(32'd366, weekday);
            check_day(32'h7fffffff, weekday);
            check_day(32'h80000000, weekday);
            check_day(32'hffffffff, weekday);
        end
        $display("Calendar PASS: %0d/%0d cases", cases_run, 7 * 14);
        $finish;
    end
endmodule
