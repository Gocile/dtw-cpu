# Weihai MIPS 指令与 SoC 接口回归。注释中的十六进制数是独立计算的写回期望。
    .text
    .set noreorder
    .set noat
    .globl _start
_start:
    addiu $1, $0, -1        # = ffffffff
    addiu $2, $0, 1         # = 00000001
    lui   $3, 0x8000        # = 80000000
    addiu $4, $3, -1        # = 7fffffff
    addu  $5, $4, $2        # = 80000000
    subu  $6, $3, $2        # = 7fffffff
    slt   $7, $3, $4        # = 00000001
    slt   $7, $4, $3        # = 00000000
    sltu  $8, $3, $4        # = 00000000
    sltu  $8, $4, $3        # = 00000001
    and   $9, $3, $4        # = 00000000
    or    $9, $3, $2        # = 80000001
    xor   $10, $9, $1       # = 7ffffffe
    nor   $11, $9, $0       # = 7ffffffe
    sll   $12, $2, 31       # = 80000000
    srl   $13, $9, 31       # = 00000001
    sra   $14, $9, 31       # = ffffffff
    sra   $14, $9, 0        # = 80000001
    addiu $0, $1, 9
    addu  $15, $0, $2       # = 00000001
    addiu $16, $0, 0x48     # = 00000048
    sw    $9, -8($16)
    sw    $10, -4($16)
    lw    $17, -4($16)      # = 7ffffffe
    lw    $18, -8($16)      # = 80000001
    beq   $18, $9, equal
    addiu $15, $0, 99       # 错误路径
equal:
    beq   $18, $2, bad
    addiu $15, $15, 1       # = 00000002
    bne   $18, $9, bad
    bne   $17, $18, unequal
    addiu $15, $0, 98       # 错误路径
unequal:
    addiu $19, $0, 2        # = 00000002
loop:
    addiu $19, $19, -1      # = 00000001,00000000
    bne   $19, $0, loop
    j     call_site
    addiu $15, $0, 97       # j 必须跳过此条
routine:
    addu  $23, $22, $0      # = @return_here
    jr    $31
    addiu $15, $0, 96       # jr 必须跳过此条
call_site:
    jal   routine           # = @return_here
    addu  $22, $31, $0      # = @return_here
return_here:
    addiu $15, $15, 1       # = 00000003
    lui   $20, 0xbfb0       # = bfb00000
    addiu $20, $20, -4016   # = bfaff050
    lui   $21, 0x4d49       # = 4d490000
    addiu $21, $21, 0x5053  # = 4d495053
    sw    $21, 0($20)       # 写入 SoC 数码管，值为 ASCII "MIPS"
    lw    $24, 0($20)       # = 4d495053
    j     finish
bad:
    j     bad
    sll   $0, $0, 0
    .org 0x400
finish:
    addu  $25, $24, $0      # = 4d495053
    j     finish
    sll   $0, $0, 0
