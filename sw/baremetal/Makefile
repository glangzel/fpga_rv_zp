# ============================================================================
# Step 2: Bare-metal UART Test Build Makefile
# ============================================================================
CROSS_COMPILE ?= riscv64-zephyr-elf-
CC      := $(CROSS_COMPILE)gcc
OBJCOPY := $(CROSS_COMPILE)objcopy
OBJDUMP := $(CROSS_COMPILE)objdump

CFLAGS  := -march=rv32im_zicsr -mabi=ilp32 -Os -Wall -Wextra -ffreestanding -nostdlib
LDFLAGS := -T linker.ld -nostdlib

TARGET  := baremetal_test

all: $(TARGET).hex

$(TARGET).elf: start.S main.c linker.ld
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ start.S main.c
	$(OBJDUMP) -d $@ > $(TARGET).dis

$(TARGET).bin: $(TARGET).elf
	$(OBJCOPY) -O binary $< $@

$(TARGET).hex: $(TARGET).bin
	python3 ../scripts/bin2hex.py --input $< --output $@ --size 65536

clean:
	rm -f $(TARGET).elf $(TARGET).bin $(TARGET).hex $(TARGET).dis

.PHONY: all clean
