// Guest for audio_root.py. These synthetic frames carry only a resource label,
// a four-byte format marker, and the callback chain expected by the diagnostic.
extern char sites[];
extern int probe(unsigned *doc, int status, int **error);

int main(int argc, char **argv)
{
    unsigned doc[128] = {0};
    int status = 0, *error = &status;
    unsigned node[] = {0, 1234};
    doc[7] = (unsigned)node;
    if (argc > 1) return *(unsigned char *)(sites + (0xdf5dd5 - 0xba50)) != 0x0d;
    if (probe(doc, 0, &error) != 1234 || status || doc[0] != 1) return 1;
    if (probe(doc, 17, &error) != 17 || status != 17 || doc[0] != 2) return 2;

    unsigned *parser = doc + 0x98/4, *callback = doc + 52, *loader = doc + 100;
    parser[0] = (unsigned)callback;
    parser[1] = (unsigned)sites + (0xf75a6b - 0xba50);
    callback[0] = (unsigned)loader;
    callback[1] = (unsigned)sites + (0xf13d25 - 0xba50);
    loader[1] = (unsigned)sites + (0xf16b43 - 0xba50);
    char *label = (char *)loader - 0x44;
    __builtin_memcpy(label, "._test.var", 11);
    loader[-0x48/4] = (unsigned)label;
    loader[-0x24/4] = (unsigned)"\0\x05\x16\x07";
    loader[-0x20/4] = 4;
    doc[7] = 0;
    if (probe(doc, 0, &error) != 2 || status != 2 || doc[0] != 3) return 3;
    doc[7] = (unsigned)node;
    if (probe(doc, 0, &error) != 1234 || doc[0] != 4) return 4;
    return 0;
}
