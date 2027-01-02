# Putting Pattern B on a real A500

`patternb build` writes `target/patternb/PatternB.adf`, 901,120 bytes, a standard double density
image with its own boot block. It contains no system files and needs no Workbench.

## Write a floppy

You need a 720 KiB (double density) 3.5 inch disk. Everything on it is replaced.

- **Greaseweazle or a similar flux writer on a PC:**
  `gw write --format=amiga.amigados PatternB.adf`
- **An Amiga with a second way to receive files** (serial cable, CompactFlash, network): copy the
  ADF over and write it to DF0 with any ADF to disk tool.
- **Gotek or another floppy emulator:** copy the ADF to the USB stick. Leave the image writable
  if you want to save songs.

## Play

1. Switch the machine off, put the disk in DF0, switch on.
2. A Kickstart 1.2 or later A500 should start it. The sky comes up while the rest loads.
3. Leave the write tab closed if you want to save. Open it to protect the disk. The program works
   either way and says so when it cannot save.
4. Keep a second copy. Saves go to this same disk, and the program refuses to write to any disk
   that is not its own.

To go back to Workbench, switch off or reset. The program takes the whole machine.

## What has been tested, and how

All of this was in the PUAE emulator core with its exact 68000 setting, not on hardware.

- 512 KiB Chip RAM and no expansion, started by an original bench ROM in
  `asm/studio/benchrom.s`. That ROM provides the three system calls the boot block uses. It is
  not a Kickstart and is not on the disk.
- 512 KiB Chip RAM plus 256 KiB of trapdoor memory, started by the AROS ROM built into the core.
  That ROM did not finish starting in 512 KiB alone, even with a blank disk.

## What has not been tested

- Any real Amiga, any real floppy drive, any Gotek.
- Any Kickstart from Commodore, including 1.2 and 1.3.
- NTSC machines. The screen is laid out for PAL and will be cut off at 60 Hz.
- A600, A1200 and accelerated machines. The program sets plain fetch mode and waits by raster
  line, but nobody has tried it there.
- Changing disks in a real drive. The program reads the drive's change line, and the emulator run
  empties the drive and swaps in a foreign disk and a second Pattern B disk, but drives differ.
- The sound through real Paula filters and speakers, or by ear at all.

## If you try it

Please note the machine, chipset revision, Kickstart version, memory, drive type, how the disk
was written, how long the title took to appear, and whether a save came back after power off.
