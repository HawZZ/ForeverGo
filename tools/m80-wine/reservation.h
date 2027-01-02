/* M80 local change to Wine loader/main.c, LGPL-2.1-or-later.
 * Same address ranges as the 64-bit Wine loader/preloader.c and
 * dlls/ntdll/unix/virtual.c (mmap_init). Use only free space. No target
 * process inspection, no hooks, no changes to any existing mapped region. */
#ifndef MAP_FIXED_NOREPLACE
#define MAP_FIXED_NOREPLACE 0x100000
#endif

static struct wine_preload_info m80_ranges[6];
static unsigned int m80_count;
enum slot_result { SLOT_UNAVAILABLE, SLOT_TAKEN, SLOT_RESERVED };

static void m80_message( const char *msg )
{
    /* Only constant event names. No paths, command lines or environment. */
    (void)write( 2, msg, strlen(msg) );
}

static enum slot_result m80_reserve( uintptr_t base, size_t length )
{
    void *wanted = (void *)base;
    int flags = MAP_ANONYMOUS | MAP_PRIVATE | MAP_NORESERVE;
    void *addr = mmap( wanted, length, PROT_NONE, flags | MAP_FIXED_NOREPLACE, -1, 0 );
    if (addr == MAP_FAILED && errno == EEXIST) return SLOT_TAKEN;
    if (addr == MAP_FAILED && errno == EINVAL)
        addr = mmap( wanted, length, PROT_NONE, flags, -1, 0 );
    if (addr == MAP_FAILED) return SLOT_UNAVAILABLE;
    if (addr != wanted)  /* Kernels without NOREPLACE can treat it as a hint. */
    {
        munmap( addr, length );
        return SLOT_UNAVAILABLE;
    }
    m80_ranges[m80_count++] = (struct wine_preload_info){addr, length};
    return SLOT_RESERVED;
}

/* A second exec is only permitted for the very same private Wine entry,
 * on a confirmed EEXIST before ntdll and the guest have run. Kernel exec
 * keeps the PID. No replay of a running process, a login, or a command. */
static int m80_same_file( const char *a, const char *b )
{
    struct stat x, y;
    if (!a || !b || a[0] != '/' || b[0] != '/') return 0;
    if (stat(a,&x) || stat(b,&y)) return 0;
    return S_ISREG(x.st_mode) && x.st_dev == y.st_dev && x.st_ino == y.st_ino;
}

static void m80_prepare( char **argv )
{
    const char *mode = getenv("M80_WINE_START");
    const char *host = getenv("WINEMU_HOST_PKG");
    const char *loader = getenv("M80_WINE_ENTRY");
    const char *stage = getenv("M80_WINE_ROUND");
    const char *rounds[] = {"1","2","3","4","5","6","7","8","9"};
    int retry = 0;
    if (!host || strcmp(host, "app.wowforeverytouch.m80") || !mode ||
        (strcmp(mode,"reserve") && strcmp(mode,"recover")) || wine_main_preload_info)
        return;
    if (stage)
    {
        if (stage[0] < '1' || stage[0] > '9' || stage[1]) return;
        retry = stage[0] - '0';
    }

    /* The only address essential to this experiment is the Win64 shared
     * data slot. Leave an occupied mapping alone and let Wine decide. */
    enum slot_result state = m80_reserve( 0x7ffe0000, 0x10000 );
    if (state == SLOT_TAKEN)
    {
        m80_message("M80Wine slot occupied\n");
        if (!strcmp(mode, "recover") && retry < 9 && argv && m80_same_file(argv[0], loader) &&
            !setenv("M80_WINE_ROUND", rounds[retry], 1))
        {
            /* Use Wine's normal exec path for child loaders. If the OS cannot
             * run it, simply continue with Wine's standard startup logic. */
            m80_message("M80Wine same entry\n");
            execv( argv[0], argv );
            m80_message("M80Wine exec failed\n");
        }
    }
    if (retry || state == SLOT_TAKEN) unsetenv("M80_WINE_ROUND");
    if (state != SLOT_RESERVED)
    {
        if (state != SLOT_TAKEN) m80_message("M80Wine slot unsupported\n");
        return;
    }
    /* Publish a sorted, terminated list of successful reservations only.
     * Failure to reserve a large optional range must not move or delete
     * any previous allocation. */
    m80_message("M80Wine slot reserved\n");
    m80_reserve( 0x00010000, 0x00100000 );
    m80_reserve( 0x00110000, 0x67ef0000 );
    m80_reserve( 0x7f000000, 0x00fe0000 );
    m80_reserve( UINT64_C(0x7ffffe000000), 0x01ff0000 );
    for (unsigned int i = 1; i < m80_count; ++i)
    {
        struct wine_preload_info r = m80_ranges[i];
        unsigned int j = i;
        while (j && (uintptr_t)m80_ranges[j-1].addr > (uintptr_t)r.addr)
        {
            m80_ranges[j] = m80_ranges[j-1];
            --j;
        }
        m80_ranges[j] = r;
    }
    wine_main_preload_info = m80_ranges;
}
