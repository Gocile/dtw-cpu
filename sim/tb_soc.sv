`timescale 1ns / 1ps
module tb_soc;
    reg clk = 0;
    reg resetn = 0;
    always #5 clk = ~clk;

    wire [31:0] pc, wb_data, num_data;
    wire [3:0] wb_we;
    wire [4:0] wb_reg;
    wire open_trace;
    soc_lite_top dut (
        .clk(clk), .resetn(resetn),
        .switch_1(8'hff), .btn_key_row(4'b0), .btn_step(2'b11),
        .led(), .led_rg0(), .led_rg1(), .num_csn(), .num_a_g(),
        .num_data(num_data), .btn_key_col(),
        .debug_wb_pc(pc), .debug_wb_rf_wen(wb_we),
        .debug_wb_rf_wnum(wb_reg), .debug_wb_rf_wdata(wb_data),
        .open_trace(open_trace)
    );

    localparam [31:0] END_PC = 32'h1c00_0400;
    integer wb_file, pc_file, fields, flag;
    integer matched = 0, retired = 0, cycles = 0, stores = 0;
    reg [31:0] ref_pc, ref_reg, ref_data, next_retire_pc;

    initial begin
        wb_file = $fopen("trace/golden_trace.txt", "r");
        pc_file = $fopen("trace/retire_pc.txt", "r");
        if (!wb_file || !pc_file) $fatal(1, "Missing Weihai MIPS reference trace");
        repeat (8) @(negedge clk);
        resetn = 1;
    end

    always @(posedge clk) begin
        if (resetn && dut.cpu_resetn) begin
            cycles = cycles + 1;
            if (cycles > 10000) $fatal(1, "Timeout");
            if ($isunknown({wb_we, pc, dut.cpu_data_we})) $fatal(1, "Unknown commit signals");
            if (pc != 0) begin
                fields = $fscanf(pc_file, "%h", next_retire_pc);
                if (fields != 1 || pc !== next_retire_pc)
                    $fatal(1, "Retire #%0d PC=%h expected %h", retired+1, pc, next_retire_pc);
                retired = retired + 1;
            end
            if (wb_we != 0) begin
                fields = $fscanf(wb_file, "%h %h %h %h", flag, ref_pc, ref_reg, ref_data);
                if (fields != 4 || flag != 1 || open_trace !== 1'b1 || wb_we !== 4'hf ||
                    pc !== ref_pc || {27'b0, wb_reg} !== ref_reg || wb_data !== ref_data)
                    $fatal(1, "Write #%0d PC=%h r%0d=%h expected PC=%h r%0d=%h",
                           matched+1, pc, wb_reg, wb_data, ref_pc, ref_reg, ref_data);
                matched = matched + 1;
            end
            if (dut.cpu_data_we) begin
                case (stores)
                    0: if ({dut.cpu_data_addr,dut.cpu_data_wdata} !== 64'h00000040_80000001) $fatal(1, "RAM store 1");
                    1: if ({dut.cpu_data_addr,dut.cpu_data_wdata} !== 64'h00000044_7ffffffe) $fatal(1, "RAM store 2");
                    2: if ({dut.cpu_data_addr,dut.cpu_data_wdata} !== 64'hbfaff050_4d495053) $fatal(1, "MMIO store");
                    default: $fatal(1, "Extra store");
                endcase
                stores = stores + 1;
            end
            if (pc == END_PC) begin
                fields = $fscanf(wb_file, "%h", flag);
                if (fields == 1 || !$feof(wb_file)) $fatal(1, "Unconsumed writeback reference");
                fields = $fscanf(pc_file, "%h", ref_pc);
                if (fields == 1 || !$feof(pc_file)) $fatal(1, "Unconsumed retirement reference");
                if (stores != 3 || num_data !== 32'h4d495053) $fatal(1, "Wrong final memory signature");
                $display("Test PASS!!!");
                $display("Weihai MIPS: %0d retired, %0d register writes, %0d stores, %0d clocks.",
                         retired, matched, stores, cycles);
                $fclose(wb_file);
                $fclose(pc_file);
                $finish;
            end
        end
    end
endmodule
