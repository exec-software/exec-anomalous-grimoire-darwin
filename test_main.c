/* Standalone ABI fixture. The public C declarations live in Dimension. */
extern long write(int, const void *, unsigned long);
extern int *__error(void);
_Noreturn void _exit(int status);

int main(void) {
    static const char message[] = "main returned\n";
    if (write(1, message, sizeof message - 1) != (long)(sizeof message - 1)) {
        return 1;
    }
#if defined(CALL_EXIT)
    _exit(0);
#elif defined(CHECK_ERRNO)
    return *__error() != 0;
#else
    return 0;
#endif
}
