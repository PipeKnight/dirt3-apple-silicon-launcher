/* Caller and synchronous callback share the thread's errno. Exercise
 * both a first __error() in the callback and an already cached pointer. */
extern int *__error(void);
extern int close(int);
typedef struct { long signature; int opaque; } once_t;
extern int pthread_once(once_t *, void (*)(void));

static volatile int *slot;
static int count, failed;

static void init(void)
{
    ++count;
    volatile int *p = __error();
    if (slot && (slot != p || *p != 42)) failed = 1;
    slot = p;
    if (close(-1) != -1 || *slot != 9) failed = 2;
    *slot = 73; /* Last guest instruction affecting errno before the return. */
}

int main(void)
{
    once_t keys[2] = {{0x30B1BCBA, 0}, {0x30B1BCBA, 0}};
    for (int i = 0; i < 2; ++i) {
        if (pthread_once(&keys[i], init) || count != i + 1) return 1;
        if (failed || !slot) return 2;
        if (*slot != 73 || __error() != slot || *slot != 73) return 3 + i;
        *slot = 42;
        if (pthread_once(&keys[i], init) || count != i + 1 || *slot != 42) return 5;
    }
    return 0;
}
