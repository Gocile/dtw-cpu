# Weihai MIPS，小端。数据 RAM 中 [0] = 经过的天数，[4] = 起始星期，[8] = 结果。
# 星期一至日对应 1..7。每轮处理天数的一个二进制位。
    .text
    .set noreorder
    .globl _start
_start:
    lw      $4, 0($0)
    lw      $5, 4($0)
    addiu   $6, $5, -1           # 内部用 0..6 表示星期
    addiu   $7, $0, 7
    addiu   $8, $0, 1            # 当前位的掩码
    addiu   $9, $0, 1            # 当前位的权重 (2^i) mod 7
bit_loop:
    and     $10, $4, $8
    beq     $10, $0, advance
    sll     $0, $0, 0
    addu    $6, $6, $9
    sltu    $10, $6, $7
    bne     $10, $0, advance
    sll     $0, $0, 0
    subu    $6, $6, $7
advance:
    addu    $9, $9, $9
    sltu    $10, $9, $7
    bne     $10, $0, next_bit
    sll     $0, $0, 0
    subu    $9, $9, $7
next_bit:
    sll     $8, $8, 1
    bne     $8, $0, bit_loop
    sll     $0, $0, 0
    addiu   $6, $6, 1
    sw      $6, 8($0)
done:
    j       done
    sll     $0, $0, 0
