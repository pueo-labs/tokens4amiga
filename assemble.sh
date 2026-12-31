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

m68k-linux-gnu-as -m68000 --fatal-warnings -o target/weather.o asm/weather.s
for base in 4000 34000; do
    m68k-linux-gnu-ld -Ttext=0x$base -Map=target/weather-$base.map -o target/weather-$base.elf target/weather.o
    m68k-linux-gnu-objcopy -O binary -j .text target/weather-$base.elf target/weather-$base.bin
done
cmp target/weather-4000.bin target/weather-34000.bin
cp target/weather-4000.bin target/weather.bin
wc -c target/weather.bin

m68k-linux-gnu-as -m68000 --fatal-warnings -o target/harbor.o asm/harbor.s
for base in 4000 34000; do
    m68k-linux-gnu-ld -Ttext=0x$base -Map=target/harbor-$base.map -o target/harbor-$base.elf target/harbor.o
    m68k-linux-gnu-objcopy -O binary -j .text target/harbor-$base.elf target/harbor-$base.bin
done
cmp target/harbor-4000.bin target/harbor-34000.bin
cp target/harbor-4000.bin target/harbor.bin
wc -c target/harbor.bin

m68k-linux-gnu-as -m68000 --fatal-warnings -o target/lowwater.o asm/lowwater.s
for base in 4000 34000; do
    m68k-linux-gnu-ld -Ttext=0x$base -Map=target/lowwater-$base.map -o target/lowwater-$base.elf target/lowwater.o
    m68k-linux-gnu-objcopy -O binary -j .text target/lowwater-$base.elf target/lowwater-$base.bin
done
cmp target/lowwater-4000.bin target/lowwater-34000.bin
cp target/lowwater-4000.bin target/lowwater.bin
wc -c target/lowwater.bin

m68k-linux-gnu-as -m68000 --fatal-warnings -o target/mixdown.o asm/mixdown.s
for base in 4000 34000; do
    m68k-linux-gnu-ld -Ttext=0x$base -Map=target/mixdown-$base.map -o target/mixdown-$base.elf target/mixdown.o
    m68k-linux-gnu-objcopy -O binary -j .text target/mixdown-$base.elf target/mixdown-$base.bin
done
cmp target/mixdown-4000.bin target/mixdown-34000.bin
cp target/mixdown-4000.bin target/mixdown.bin
wc -c target/mixdown.bin
