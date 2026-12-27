/* Optional i386 microbenchmark. Each row gives elapsed ns for N calls, including
 * the loop and the result check. It measures the bridge, not game FPS. */
typedef unsigned long long ticks;
extern ticks clock_gettime_nsec_np(unsigned);
extern void *memchr(const void *, int, unsigned long);
extern void *memcpy(void *, const void *, unsigned long);
extern int pthread_key_create(unsigned long *, void (*)(void *));
extern int pthread_key_delete(unsigned long);
extern int pthread_setspecific(unsigned long, const void *);
extern void *pthread_getspecific(unsigned long);
extern int printf(const char *, ...);

enum { monotonic = 6, N = 262144 };
static unsigned char src[64], dst[64];

int main(void)
{
    unsigned long key;
    if (pthread_key_create(&key, 0) || pthread_setspecific(key, src)) return 1;
    src[15] = 123;
    for (int batch = 0; batch <= 8; ++batch) {
        ticks start = clock_gettime_nsec_np(monotonic);
        for (int i = 0; i < N; ++i)
            if (memchr(src, 123, 16) != src + 15) return 2;
        ticks middle = clock_gettime_nsec_np(monotonic);
        for (int i = 0; i < N; ++i) {
            src[63] = (unsigned char)i;
            if (memcpy(dst, src, 64) != dst || dst[63] != (unsigned char)i) return 3;
        }
        ticks last = clock_gettime_nsec_np(monotonic);
        for (int i = 0; i < N; ++i)
            if (pthread_getspecific(key) != src) return 4;
        ticks end = clock_gettime_nsec_np(monotonic);
        if (!(start < middle && middle < last && last < end)) return 5;
        if (batch)
            printf("%d,%d,%llu,%llu,%llu\n", batch, N, middle - start, last - middle, end - last);
    }
    return pthread_key_delete(key);
}
