`timescale 1ns / 1ps

module mycpu_top(
    input          clk,
    input          resetn,
    output         inst_sram_we,
    output  [31:0] inst_sram_addr,
    output  [31:0] inst_sram_wdata,
    input   [31:0] inst_sram_rdata,
    output         data_sram_we,
    output  [31:0] data_sram_addr,
    output  [31:0] data_sram_wdata,
    input   [31:0] data_sram_rdata,
    output  [31:0] debug_wb_pc,
    output  [ 3:0] debug_wb_rf_we,
    output  [ 4:0] debug_wb_rf_wnum,
    output  [31:0] debug_wb_rf_wdata
);

    // IR 和两个源操作数跨周期保持。PC 只在本条指令提交时更新。
    typedef enum logic [2:0] {FETCH, DECODE, EXECUTE, MEMORY, LOAD_CAPTURE, WRITEBACK} state_t;
    state_t state;
    logic [31:0] pc, seq_pc, inst, rs_value, rt_value, alu_out, load_data;
    logic        delay_slot;
    logic [31:0] delayed_target;

    wire [5:0] op = inst[31:26];
    wire [5:0] funct = inst[5:0];
    wire [4:0] rs = inst[25:21], rt = inst[20:16], rd = inst[15:11];
    wire [31:0] imm = {{16{inst[15]}}, inst[15:0]};
    wire rtype = op == 6'h00;
    wire jr    = rtype && funct == 6'h08;
    wire jump  = op == 6'h02;
    wire jal   = op == 6'h03;
    wire beq   = op == 6'h04;
    wire bne   = op == 6'h05;
    wire branch = beq || bne;
    wire load_word  = op == 6'h23;
    wire store_word = op == 6'h2b;
    wire is_mem = load_word || store_word;
    wire shift_imm = rtype && (funct == 6'h00 || funct == 6'h02 || funct == 6'h03);

    localparam [11:0] A_ADD = 12'h001, A_SUB = 12'h002, A_SLT = 12'h004,
                      A_SLTU = 12'h008, A_AND = 12'h010, A_NOR = 12'h020,
                      A_OR = 12'h040, A_XOR = 12'h080, A_SLL = 12'h100,
                      A_SRL = 12'h200, A_SRA = 12'h400, A_LUI = 12'h800;
    logic [11:0] operation;
    always_comb begin
        case (op)
            6'h00: case (funct)
                6'h21: operation = A_ADD; // addu
                6'h23: operation = A_SUB; // subu
                6'h24: operation = A_AND;
                6'h25: operation = A_OR;
                6'h26: operation = A_XOR;
                6'h27: operation = A_NOR;
                6'h2a: operation = A_SLT;
                6'h2b: operation = A_SLTU;
                6'h00: operation = A_SLL;
                6'h02: operation = A_SRL;
                6'h03: operation = A_SRA;
                default: operation = 12'b0;
            endcase
            6'h03, 6'h04, 6'h05, 6'h09, 6'h23, 6'h2b: operation = A_ADD;
            6'h0f: operation = A_LUI;
            default: operation = 12'b0;
        endcase
    end

    wire fetching = state == FETCH;
    logic [31:0] alu_a, alu_b;
    always_comb begin
        alu_a = rs_value;
        alu_b = rt_value;
        if (fetching) begin
            alu_a = pc;
            alu_b = 32'd4;
        end else if (jal || branch) begin
            alu_a = seq_pc;
            alu_b = jal ? 32'd4 : (imm << 2);
        end else if (shift_imm) begin
            alu_a = rt_value;
            alu_b = {27'b0, inst[10:6]};
        end else if (!rtype) begin
            alu_b = op == 6'h0f ? {inst[15:0], 16'b0} : imm;
        end
    end
    wire [31:0] alu_result;
    alu u_alu(.alu_op(fetching ? A_ADD : operation), .alu_src1(alu_a),
              .alu_src2(alu_b), .alu_result(alu_result));

    wire [4:0] dest = jal ? 5'd31 : (rtype ? rd : rt);
    wire [31:0] wb_data = load_word ? load_data : alu_out;
    wire rf_we = resetn && state == WRITEBACK && (|operation) &&
                 !branch && !store_word && dest != 5'd0;
    wire [31:0] rs_read, rt_read;
    regfile u_regfile(.clk(clk), .raddr1(rs), .rdata1(rs_read),
                      .raddr2(rt), .rdata2(rt_read), .we(rf_we),
                      .waddr(dest), .wdata(wb_data));

    assign inst_sram_we    = 1'b0;
    assign inst_sram_addr  = pc;
    assign inst_sram_wdata = 32'b0;
    assign data_sram_addr  = (state == MEMORY || state == LOAD_CAPTURE) ? alu_out : 32'b0;
    assign data_sram_we    = resetn && state == MEMORY && store_word;
    assign data_sram_wdata = rt_value;

    wire retire = (resetn && state == WRITEBACK) || data_sram_we;
    assign debug_wb_pc       = retire ? pc : 32'b0;
    assign debug_wb_rf_we    = {4{rf_we}};
    assign debug_wb_rf_wnum  = dest;
    assign debug_wb_rf_wdata = wb_data;

    wire [31:0] jump_target = {seq_pc[31:28], inst[25:0], 2'b00};
    wire take_branch = (beq && rs_value == rt_value) || (bne && rs_value != rt_value);
    always_ff @(posedge clk) begin
        if (!resetn) begin
            pc         <= 32'h1c00_0000;
            state      <= FETCH;
            delay_slot <= 1'b0;
        end else begin
            if (retire) begin
                // 手册中 jal 有一条延迟槽；j、jr 直接转到目标。
                if (delay_slot)       pc <= delayed_target;
                else if (jump)        pc <= jump_target;
                else if (jr)          pc <= rs_value;
                else if (take_branch) pc <= alu_out;
                else                  pc <= seq_pc;
                delay_slot <= jal && !delay_slot;
                if (jal) delayed_target <= jump_target;
            end
            case (state)
                FETCH: begin
                    inst   <= inst_sram_rdata;
                    seq_pc <= alu_result;
                    state  <= DECODE;
                end
                DECODE: begin
                    rs_value <= rs_read;
                    rt_value <= rt_read;
                    state    <= EXECUTE;
                end
                EXECUTE: begin
                    alu_out <= alu_result;
                    if (is_mem) state <= MEMORY;
                    else        state <= WRITEBACK;
                end
                MEMORY: begin
                    if (store_word) state <= FETCH;
                    else            state <= LOAD_CAPTURE;
                end
                LOAD_CAPTURE: begin
                    // 地址稳定两拍，兼容普通 RAM 的异步读和 confreg 的同步读。
                    load_data <= data_sram_rdata;
                    state     <= WRITEBACK;
                end
                WRITEBACK: state <= FETCH;
                default:   state <= FETCH;
            endcase
        end
    end
endmodule
