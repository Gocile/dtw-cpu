#include "Vsoc_lite_top.h"
#include "verilated.h"
#include "verilated_fst_c.h"
#include <cstdint>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

// The static API works with both Verilator 4.x and 5.x.
static vluint64_t main_time = 0;
double sc_time_stamp() { return static_cast<double>(main_time); }
struct Record { uint32_t pc, reg, value; };

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    std::string reference = "trace/golden_trace.txt";
    std::string waveform = "dump.fst";
    uint64_t max_cycles = 500000;
    try {
        for (int i = 1; i < argc; ++i) {
            const std::string arg = argv[i];
            if (arg == "--no-wave") waveform.clear();
            else if (arg == "--trace-ref" && i + 1 < argc) reference = argv[++i];
            else if (arg == "--wave" && i + 1 < argc) waveform = argv[++i];
            else if (arg == "--max-cycles" && i + 1 < argc) max_cycles = std::stoull(argv[++i]);
            else throw std::runtime_error("Unknown or incomplete option: " + arg);
        }
        std::ifstream input(reference);
        if (!input) throw std::runtime_error("Cannot open reference: " + reference);
        std::vector<Record> expected;
        std::string line;
        unsigned line_number = 0;
        while (std::getline(input, line)) {
            ++line_number;
            if (line.find_first_not_of(" \t\r") == std::string::npos) continue;
            std::istringstream row(line);
            uint32_t flag;
            Record record;
            std::string extra;
            if (!(row >> std::hex >> flag >> record.pc >> record.reg >> record.value)
                || record.reg > 31 || (row >> extra))
                throw std::runtime_error("Malformed reference at line " + std::to_string(line_number));
            if (flag) expected.push_back(record);
        }
        if (expected.empty()) throw std::runtime_error("Reference contains no comparisons");

        Verilated::traceEverOn(!waveform.empty());
        Vsoc_lite_top top;
        VerilatedFstC wave;
        if (!waveform.empty()) {
            top.trace(&wave, 3);
            wave.open(waveform.c_str());
        }
        auto step = [&](bool clk) {
            top.clk = clk;
            top.eval();
            if (!waveform.empty()) wave.dump(main_time);
            ++main_time;
        };
        top.resetn = 0;
        top.switch_1 = 0xff;
        top.btn_key_row = 0;
        top.btn_step = 3;
        for (int i = 0; i < 8; ++i) { step(false); step(true); }
        top.resetn = 1;

        size_t matched = 0;
        bool passed = false;
        for (uint64_t cycle = 0; cycle < max_cycles && !Verilated::gotFinish(); ++cycle) {
            step(false);
            // Sample the retiring instruction BEFORE its register/PC update.
            const uint32_t pc = top.debug_wb_pc;
            if (top.debug_wb_rf_wen && top.debug_wb_rf_wnum && top.open_trace) {
                if (matched == expected.size()) {
                    std::cerr << "FAIL: extra writeback after reference EOF at PC 0x"
                              << std::hex << pc << '\n';
                    break;
                }
                const auto& ref = expected[matched];
                if (top.debug_wb_rf_wen != 0xf || pc != ref.pc
                    || top.debug_wb_rf_wnum != ref.reg || top.debug_wb_rf_wdata != ref.value) {
                    std::cerr << "FAIL: trace mismatch at record " << std::dec << matched + 1 << '\n'
                              << "  expected: PC=0x" << std::hex << ref.pc << " r" << std::dec
                              << ref.reg << "=0x" << std::hex << ref.value << '\n'
                              << "  actual:   PC=0x" << pc << " r" << std::dec
                              << unsigned(top.debug_wb_rf_wnum) << "=0x" << std::hex
                              << top.debug_wb_rf_wdata << '\n';
                    break;
                }
                ++matched;
            }
            step(true);
            if (pc == 0x1c000400) {
                if (matched != expected.size()) {
                    std::cerr << "FAIL: reached END_PC with " << matched << '/' << expected.size()
                              << " records checked\n";
                } else if (top.num_data != 0x4d495053) {
                    std::cerr << "FAIL: incorrect Weihai MIPS completion signature, num_data=0x"
                              << std::hex << top.num_data << '\n';
                } else {
                    passed = true;
                    std::cout << "Test PASS!!!\nMatched " << matched << '/' << expected.size()
                              << " reference records in " << cycle + 1 << " cycles.\n"
                              << "Final num_data = 0x" << std::hex << std::setw(8) << std::setfill('0')
                              << top.num_data << ", END_PC = 0x" << pc << '\n';
                }
                break;
            }
            if (cycle + 1 == max_cycles)
                std::cerr << "FAIL: timeout after " << std::dec << max_cycles << " cycles at PC 0x"
                          << std::hex << top.debug_wb_pc << '\n';
        }
        top.final();
        if (!waveform.empty()) wave.close();
        return passed ? 0 : 1;
    } catch (const std::exception& e) {
        std::cerr << "FAIL: " << e.what() << '\n';
        return 1;
    }
}
