// Mirror Feral's varispeed -> converter graph with synthetic samples.
// AudioUnitRender pulls data in memory. No speaker or microphone is used.
typedef void *Obj;
typedef unsigned u32;
#define STREAM_FORMAT 8
#define INPUT_SCOPE 1
#define OUTPUT_SCOPE 2
#define RENDER_CALLBACK 23
#define QUALITY 26
struct ASBD {
    double rate;
    u32 format, flags, bpp, fpp, bpf, ch, bits, reserved;
};
struct Stamp {
    double sampleTime;
    unsigned pad[12];
    unsigned flags, reserved;
};
struct Buffer {
    u32 ch, bytes;
    float *data;
};
struct List {
    u32 n;
    struct Buffer b[2];
};
int NewAUGraph(Obj *);
int AUGraphOpen(Obj);
int AUGraphAddNode(Obj, const void *, int *);
int AUGraphNodeInfo(Obj, int, void *, Obj *);
int AUGraphConnectNodeInput(Obj, int, int, int, int);
int AUGraphInitialize(Obj);
int AudioUnitSetProperty(Obj, int, int, int, void *, int);
int AudioUnitRender(Obj, unsigned *, void *, int, int, struct List *);
int DisposeAUGraph(Obj);
int printf(const char *, ...);
static int render(void *p, unsigned *f, void *ts, unsigned bus, unsigned frames, struct List *list)
{
    if (!list || list->n != (unsigned)p)
        return -50;
    for (unsigned i = 0; i < list->n; i++) {
        struct Buffer *b = list->b + i;
        if (!b->data || b->bytes < 4 * frames)
            return -50;
        for (unsigned j = 0; j < frames; j++)
            b->data[j] = i ? -.25f : .5f;
    }
    return 0;
}
#define CHECK(x)                                                                                             \
    do {                                                                                                     \
        int status = (x);                                                                                    \
        if (status) {                                                                                        \
            printf("line %d status %d\n", __LINE__, status);                                                 \
            return __LINE__;                                                                                 \
        }                                                                                                    \
    } while (0)
static int test(unsigned n, unsigned rate)
{
    Obj graph = 0, vari = 0, conv = 0;
    int a, b;
    CHECK(NewAUGraph(&graph));
    CHECK(AUGraphOpen(graph));
    unsigned desc[5] = {'aufc', 'vari', 'appl', 0, 0};
    CHECK(AUGraphAddNode(graph, desc, &a));
    CHECK(AUGraphNodeInfo(graph, a, 0, &vari));
    // 41 is non-interleaved packed Float32, 9 is interleaved packed Float32.
    struct ASBD planar = {rate, 'lpcm', 41, 4, 1, 4, n, 32, 0},
                packed = {rate, 'lpcm', 9, n * 4, 1, n * 4, n, 32, 0};
    CHECK(AudioUnitSetProperty(vari, STREAM_FORMAT, OUTPUT_SCOPE, 0, &planar, 40));
    CHECK(AudioUnitSetProperty(vari, STREAM_FORMAT, INPUT_SCOPE, 0, &planar, 40));
    unsigned q = 127;
    CHECK(AudioUnitSetProperty(vari, QUALITY, 0, 0, &q, 4));
    desc[1] = 'conv';
    CHECK(AUGraphAddNode(graph, desc, &b));
    CHECK(AUGraphNodeInfo(graph, b, 0, &conv));
    CHECK(AudioUnitSetProperty(conv, STREAM_FORMAT, OUTPUT_SCOPE, 0, &packed, 40));
    CHECK(AudioUnitSetProperty(conv, STREAM_FORMAT, INPUT_SCOPE, 0, &planar, 40));
    void *cb[2] = {render, (void *)n};
    CHECK(AudioUnitSetProperty(vari, RENDER_CALLBACK, INPUT_SCOPE, 0, cb, 8));
    CHECK(AUGraphConnectNodeInput(graph, a, 0, b, 0));
    CHECK(AUGraphInitialize(graph));
    struct Stamp ts = {0, {0}, 1, 0};
    float out[1024];
    for (int k = 0; k < 8; k++) {
        for (unsigned j = 0; j < 1024; j++)
            out[j] = 0;
        unsigned flags = 0;
        struct List list = {1, {{n, n * 512 * 4, out}}};
        CHECK(AudioUnitRender(conv, &flags, &ts, 0, 512, &list));
        ts.sampleTime += 512;
        if (k > 0 &&
            (!(out[100] > .45f && out[100] < .55f) || (n == 2 && !(out[101] < -.20f && out[101] > -.30f))))
            return __LINE__;
    }
    CHECK(DisposeAUGraph(graph));
    printf("ok ch=%u rate=%u\n", n, rate);
    return 0;
}
int main(void)
{
    for (int n = 1; n < 3; n++) {
        int rates[] = {22050, 24000, 32000, 44100, 48000};
        for (unsigned i = 0; i < sizeof rates / sizeof rates[0]; i++) {
            int status = test(n, rates[i]);
            if (status)
                return status;
        }
    }
    return 0;
}
