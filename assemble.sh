#!/bin/sh
set -eu
mkdir -p target
m68k-linux-gnu-as -m68000 --fatal-warnings -o target/pattern.o asm/pattern.s
# The Shell loader chooses the base address. Refuse absolute code references.
for base in 0 10000; do
    m68k-linux-gnu-ld -Ttext=0x$base -Map=target/pattern-$base.map -o target/pattern-$base.elf target/pattern.o
    m68k-linux-gnu-objcopy -O binary -j .text target/pattern-$base.elf target/pattern-$base.bin
done
cmp target/pattern-0.bin target/pattern-10000.bin
wc -c target/pattern-0.bin
