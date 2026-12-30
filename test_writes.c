/* Freestanding Darwin client. The public declarations live in Dimension. */
extern long write(int, const void *, unsigned long);
extern int *__error(void);

int main(void) {
    static const char message[] = "split and repeat\n";
    const unsigned long first = sizeof "split " - 1;
    const unsigned long rest = sizeof message - 1 - first;
    for (int pass = 0; pass < 2; ++pass) {
        if (write(1, message, first) != (long)first || *__error() != 0) {
            return 1;
        }
        if (write(1, message + first, rest) != (long)rest || *__error() != 0) {
            return 2;
        }
    }
    return 0;
}
