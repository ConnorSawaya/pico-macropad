# The keypad's pins and sizes

What this project uses on the [Pimoroni Pico RGB Keypad Base](https://shop.pimoroni.com/products/pico-rgb-keypad-base) (PIM551). Handy if you want to write your own firmware or draw your own case.

## Pins

| Pico pin | Goes to |
|---|---|
| GP4 | Buttons, I2C data (SDA) |
| GP5 | Buttons, I2C clock (SCL) |
| GP17 | Lights, chip select |
| GP18 | Lights, SPI clock |
| GP19 | Lights, SPI data |

This project uses no other pins.

## Buttons

A TCA9555 chip at I2C address `0x20` reads all 16 keys. Write a `0`, then read two bytes: bit 0 of the first byte is key 0, and bit 7 of the second is key 15. A pressed key reads as 0.

Key 0 is the top left one with the Pico at the back, and they count along each row.

## Lights

There are 16 APA102 lights, in the same order as the keys. Pull GP17 low, send this, and let it go high again:

1. Four zero bytes
2. For each light: `0xE0` plus a brightness from 0 to 31, then blue, green and red from 0 to 255
3. Four more bytes to finish

## Sizes

There is no official CAD file, and the maker's drawing isn't to scale, so these are measured from product photos. Check yours before you rely on them.

| What | Size |
|---|---|
| Circuit board | 59.75 x 100.6 mm, 1.6 mm thick |
| Keys | 15 mm apart, about 10.8 mm wide |
| First row of keys, middle | 7.25 mm from the front edge |
| Pico and its USB port, middle | 78.8 mm from the front edge |
| Top of the black plate, above the board | 4.9 mm, give or take 0.2 |
| Top of the keys, above the board | 10.6 mm, give or take 0.5 |
| Rubber feet | 6.2 mm across, about 2 mm tall |

The short edges can have rough nubs of up to 0.3 mm, where the board was snapped out of its panel.
