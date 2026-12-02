#include <stdint.h>

#include <generated/csr.h>

// Text grid is 64 columns. "Hello from PicoRV32!" is 20 characters, so it
// occupies row 24, columns 21..40. Echo bytes go on the next row, column 21.
static volatile uint8_t *const vram = (volatile uint8_t *)0xA0000000;

static constexpr int kCols     = 64;
static constexpr int kHelloRow = 24;
static constexpr int kEchoRow  = 25;
static constexpr int kHelloCol = 21;

static constexpr char kHello[] = "Hello from PicoRV32!";

static void vram_putc(int row, int col, uint8_t ch)
{
    vram[row * kCols + col] = ch;
}

static int uart_getc(uint8_t *ch)
{
    if (uart_rxempty_read() != 0)
        return 0;
    *ch = static_cast<uint8_t>(uart_rxtx_read());
    // Reading rxtx does not pop the FIFO. Bit 1 of ev_pending does.
    uart_ev_pending_write(1u << CSR_UART_EV_PENDING_RX_OFFSET);
    return 1;
}

static void uart_putc(uint8_t ch)
{
    while (uart_txfull_read() != 0)
        ;
    uart_rxtx_write(ch);
}

int main()
{
    for (int i = 0; kHello[i] != '\0'; ++i)
        vram_putc(kHelloRow, kHelloCol + i, static_cast<uint8_t>(kHello[i]));

    int col = kHelloCol;
    for (;;) {
        uint8_t ch;
        if (!uart_getc(&ch))
            continue;
        vram_putc(kEchoRow, col, ch);
        ++col;
        uart_putc(ch);
    }
}
