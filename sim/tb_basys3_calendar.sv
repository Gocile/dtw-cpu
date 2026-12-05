`timescale 1ns / 1ps
module tb_basys3_calendar;
    logic clk = 0;
    logic [15:0] sw = 0;
    wire [3:0] an;
    wire [6:0] seg;
    wire dp;
    always #5 clk = ~clk;

    // Shorten only the human switch settling time.
    basys3_calendar #(.STABLE_BITS(4)) dut (.clk, .sw, .an, .seg, .dp);
    integer writes = 0, cases_run = 0;
    always @(posedge clk)
        if (dut.cpu_resetn && dut.write_enable) begin
            if (dut.address !== 32'd8) $fatal(1, "Unexpected CPU store");
            writes = writes + 1;
        end

    function automatic integer digit(input logic [6:0] segments);
        case (segments) // absolute port order {G,F,E,D,C,B,A}, active low
            7'h79: digit = 1;
            7'h24: digit = 2;
            7'h30: digit = 3;
            7'h19: digit = 4;
            7'h12: digit = 5;
            7'h02: digit = 6;
            7'h78: digit = 7;
            default: digit = -1;
        endcase
    endfunction

    task automatic check(input int weekday, input int days);
        integer old_writes, expected, clocks;
        begin
            @(negedge clk);
            old_writes = writes;
            sw = {weekday[2:0], days[12:0]};
            expected = (weekday - 1 + days) % 7 + 1;
            clocks = 0;
            while (writes == old_writes && clocks < 2600) begin
                @(negedge clk);
                clocks = clocks + 1;
            end
            if (writes != old_writes + 1 || digit(seg) != expected || an !== 4'he || dp !== 1)
                $fatal(1, "start=%0d days=%0d seg=%h expected=%0d stores=%0d",
                       weekday, days, seg, expected, writes-old_writes);
            cases_run++;
        end
    endtask

    initial begin
        integer previous;
        repeat (32) @(negedge clk);
        if (seg !== 7'h3f || writes != 0) $fatal(1, "Invalid power-up display");
        check(5, 3); // Friday + 3 -> Monday
        previous = writes;
        sw = {3'd2, 13'd99};
        repeat (5) @(negedge clk);
        sw = {3'd5, 13'd3};
        repeat (2600) @(negedge clk);
        if (writes != previous || digit(seg) != 1) $fatal(1, "Switch bounce restarted CPU");

        sw = {3'd3, 13'd51};
        repeat (150) @(negedge clk); // first calculation is still running
        check(7, 1);                // supersedes it
        repeat (200) @(negedge clk);
        if (writes != previous + 1) $fatal(1, "Stale result after interrupted run");
        for (int w = 1; w <= 7; w++) begin
            for (int n = 0; n <= 8; n++) check(w, n);
            check(w, 365);
            check(w, 366);
            check(w, 8191);
        end
        previous = writes;
        sw = 16'h1fff;
        repeat (2600) @(negedge clk);
        if (seg !== 7'h3f || writes != previous) $fatal(1, "Invalid start weekday");
        check(3, 0);
        if (cases_run != 87) $fatal(1, "Missing board cases");
        $display("Basys3 calendar PASS: 87/87 cases; invalid input, bounce and restart checked");
        $finish;
    end
endmodule
