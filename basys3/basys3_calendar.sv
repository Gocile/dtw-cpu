`timescale 1ns / 1ps
module basys3_calendar #(
    parameter integer STABLE_BITS = 20
)(
    input  wire        clk,
    input  wire [15:0] sw,
    output wire [3:0]  an,
    output logic [6:0] seg,
    output wire        dp
);
    // SW15:13 = start weekday (1..7); SW12:0 = unsigned elapsed days.
    (* ASYNC_REG = "TRUE" *) logic [15:0] sw_meta = 0, sw_sync = 0;
    logic [15:0] candidate = 0, active_input = 0;
    logic [STABLE_BITS-1:0] stable_count = 0;
    always_ff @(posedge clk) begin
        sw_meta <= sw;
        sw_sync <= sw_meta;
        if (sw_sync != candidate) begin
            candidate <= sw_sync;
            stable_count <= 0;
        end else if (!(&stable_count)) begin
            stable_count <= stable_count + 1'b1;
        end
    end

    wire apply_input = (&stable_count) && sw_sync == candidate && candidate != active_input;
    logic restart = 1;
    logic [2:0] result = 0;
    logic have_result = 0;
    wire cpu_resetn = !restart && active_input[15:13] != 0;
    wire [31:0] pc, address, write_data;
    wire write_enable;

    always_ff @(posedge clk) begin
        restart <= apply_input;
        if (apply_input) begin
            active_input <= candidate;
            have_result <= 0;
        end else if (write_enable && address == 32'd8) begin
            result <= write_data[2:0];
            have_result <= 1;
        end
    end

    // This board program only accesses three words. The original simulation
    // SoC retains its general-purpose data RAM and peripherals.
    logic [31:0] read_data;
    always_comb begin
        case (address)
            32'd0: read_data = {19'd0, active_input[12:0]};
            32'd4: read_data = {29'd0, active_input[15:13]};
            32'd8: read_data = {29'd0, result};
            default: read_data = 0;
        endcase
    end
    logic [31:0] rom [0:31];
    initial $readmemb("func/calendar.mif", rom, 0, 25);
    mycpu_top cpu (
        .clk(clk), .resetn(cpu_resetn),
        .inst_sram_addr(pc), .inst_sram_rdata(rom[pc[6:2]]),
        .inst_sram_we(), .inst_sram_wdata(),
        .data_sram_addr(address), .data_sram_rdata(read_data),
        .data_sram_we(write_enable), .data_sram_wdata(write_data),
        .debug_wb_pc(), .debug_wb_rf_we(), .debug_wb_rf_wnum(), .debug_wb_rf_wdata()
    );

    // Active-low anodes and segments; seg[0] is A, seg[6] is G.
    assign an = 4'b1110;
    assign dp = 1'b1;
    always_comb begin
        if (active_input[15:13] == 0) seg = 7'b0111111; // dash
        else if (!have_result)        seg = 7'b1111111; // calculating
        else begin
            case (result)
                3'd1: seg = 7'b1111001;
                3'd2: seg = 7'b0100100;
                3'd3: seg = 7'b0110000;
                3'd4: seg = 7'b0011001;
                3'd5: seg = 7'b0010010;
                3'd6: seg = 7'b0000010;
                3'd7: seg = 7'b1111000;
                default: seg = 7'b0111111;
            endcase
        end
    end
endmodule
