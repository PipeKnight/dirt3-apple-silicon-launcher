/* Freestanding i386 regression for the errno contract used by Vorbis at EOF. */
extern int *__error(void);
extern int close(int);
extern int pthread_create(void **, const void *, void *(*)(void *), void *);
extern int pthread_join(void *, void **);

static void *worker(void *outer)
{
    volatile int *slot = __error();
    if (slot == outer) return (void *)1;
    *slot = 73;
    if (*__error() != 73) return (void *)2;
    if (close(-1) != -1 || *slot != 9) return (void *)3; /* EBADF on Darwin */
    return 0;
}

int main(void)
{
    if (close(-1) != -1) return 1;
    volatile int *slot = __error();
    if (*slot != 9) return 2;
    *slot = 0;
    /* A memory reader reaches EOF with no intervening system call. */
    if (*__error() != 0) return 3;
    if (close(-1) != -1 || *slot != 9) return 4;
    *slot = 42;
    void *thread, *result;
    if (pthread_create(&thread, 0, worker, (void *)slot)) return 5;
    if (pthread_join(thread, &result) || result) return 6;
    if (__error() != slot || *slot != 42) return 7;
    return 0;
}
