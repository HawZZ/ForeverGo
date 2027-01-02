/* Standalone local D3D11 and Vulkan tests. No launcher IPC, network or game code. */
#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#define WINVER 0x0a00
#define _WIN32_WINNT 0x0a00
#include <windows.h>
#include <d3d11.h>
#include <dxgi.h>

_Static_assert(sizeof(void*) == 8, "ARM64 only");
int _fltused = 0;
static HWND window;
static HANDLE results;
static ID3D11Device *device;
static ID3D11DeviceContext *immediate;
static IDXGISwapChain *swap;
static ID3D11RenderTargetView *view;
static const GUID textureId = {0x6f15aaf2,0xd208,0x4e89,{0x9a,0xb4,0x48,0x95,0x35,0xd3,0x4f,0x9c}};
static const float colors[][4] = {{0.73f,0.08f,0.05f,1.0f},{0.06f,0.73f,0.09f,1.0f},{0.08f,0.06f,0.73f,1.0f}};
static const char hex[] = "0123456789abcdef";
static void writeStatus(const char *name, unsigned int status) {
    char buf[80];
    DWORD n=0, done;
    while (*name && n < 63) buf[n++] = *name++;
    buf[n++] = ' ';
    for (int i=7; i>=0; --i) buf[n++]=hex[(status>>(4*i))&15];
    buf[n++]='\n';
    if (results!=INVALID_HANDLE_VALUE) {
        WriteFile(results,buf,n,&done,NULL);
        FlushFileBuffers(results);
    }
}
/* Only this offline test executable. A stalled graphics call must not
 * leave the phone in a test window requiring a four-finger gesture.
 * Write a bounded numerical result, then exit this process alone. */
static volatile LONG completed;
static DWORD WINAPI deadline(void *unused) {
    (void)unused;
    Sleep(30000);
    if (!InterlockedCompareExchange(&completed,1,0)) {
        writeStatus("timeout",30);
        TerminateProcess(GetCurrentProcess(),61);
    }
    return 0;
}
static LRESULT CALLBACK events(HWND w, UINT message, WPARAM wp, LPARAM lp) {
    if (message==WM_CLOSE) {
        writeStatus("manualClose",0);
        ExitProcess(60);
    }
    return DefWindowProcW(w,message,wp,lp);
}
static void pump(void) {
    MSG ev;
    while(PeekMessageW(&ev,NULL,0,0,PM_REMOVE)){
        TranslateMessage(&ev);
        DispatchMessageW(&ev);
    }
}
#include "native.h"
static LONG WINAPI unhandled(EXCEPTION_POINTERS *p) {
    if (p && p->ExceptionRecord)
        writeStatus("exception",p->ExceptionRecord->ExceptionCode);
    return EXCEPTION_CONTINUE_SEARCH;
}
static void dropTarget(void) {
    if (immediate) ID3D11DeviceContext_ClearState(immediate);
    if (view) { ID3D11RenderTargetView_Release(view); view=NULL; }
    if (immediate) ID3D11DeviceContext_Flush(immediate);
}
static unsigned paint(UINT variant, UINT size, UINT interval, BOOL pacing) {
    ID3D11Texture2D *back=NULL;
    HRESULT hr=IDXGISwapChain_GetBuffer(swap,0,&textureId,(void**)&back);
    writeStatus("buffer",hr);
    if (FAILED(hr)) return 5;
    hr=ID3D11Device_CreateRenderTargetView(device,(ID3D11Resource*)back,NULL,&view);
    ID3D11Texture2D_Release(back);
    writeStatus("view",hr);
    if (FAILED(hr)) return 6;
    ID3D11DeviceContext_OMSetRenderTargets(immediate,1,&view,NULL);
    writeStatus("presentInterval",interval);
    /* Game-size test: supply up to 240 frames, paced by the launcher instead of a 30 ms sleep. */
    for (int i=0; i<(pacing ? 240 : 48); i++) {
        pump();
        const unsigned color=(variant+size+i/16)%3;
        if (!i) writeStatus("beginClear", 0);
        ID3D11DeviceContext_ClearRenderTargetView(immediate,view,colors[color]);
        if (!i) writeStatus("cleared", 0);
        hr=IDXGISwapChain_Present(swap,interval,0);
        if (i%16==0 || hr!=S_OK) writeStatus("present",(unsigned)hr);
        if(FAILED(hr)){
            writeStatus("device",ID3D11Device_GetDeviceRemovedReason(device));
            return 7;
        }
        Sleep(pacing ? 8 : 30);
    }
    dropTarget();
    return 0;
}
static unsigned run(HWND w,UINT variant,BOOL fit) {
    HMODULE d3d=LoadLibraryW(L"d3d11.dll");
    PFN_D3D11_CREATE_DEVICE_AND_SWAP_CHAIN create=d3d ?
        (PFN_D3D11_CREATE_DEVICE_AND_SWAP_CHAIN)GetProcAddress(d3d,"D3D11CreateDeviceAndSwapChain") : NULL;
    if (!create) {writeStatus("create",GetLastError());return 3;}
    static DXGI_SWAP_CHAIN_DESC desc;
    RECT area;
    if (!GetClientRect(w,&area) || area.right<=0 || area.bottom<=0) {writeStatus("window",1);return 2;}
    desc.BufferDesc.Width=fit?(UINT)area.right:640;
    desc.BufferDesc.Height=fit?(UINT)area.bottom:320;
    desc.BufferDesc.Format=DXGI_FORMAT_R8G8B8A8_UNORM;
    desc.SampleDesc.Count=1;
    desc.BufferUsage=DXGI_USAGE_RENDER_TARGET_OUTPUT;
    desc.BufferCount=2;
    desc.OutputWindow=w;
    desc.Windowed=TRUE;
    desc.SwapEffect=variant?DXGI_SWAP_EFFECT_FLIP_DISCARD:DXGI_SWAP_EFFECT_DISCARD;
    writeStatus("effect",desc.SwapEffect);
    D3D_FEATURE_LEVEL feature;
    writeStatus("beforeDevice", 0);
    HRESULT hr=create(NULL,D3D_DRIVER_TYPE_HARDWARE,NULL,0,NULL,0,D3D11_SDK_VERSION,&desc,&swap,&device,&feature,&immediate);
    writeStatus("create",hr);
    if (FAILED(hr)) return 3;
    writeStatus("feature",feature);
    unsigned result=paint(variant,0,0,fit);
    if (result) return result;
    if (fit) return 0;
    BOOL changed=SetWindowPos(w,NULL,0,0,960,450,SWP_NOMOVE|SWP_NOZORDER|SWP_NOACTIVATE);
    writeStatus("windowSize",changed?0:GetLastError());
    pump();
    writeStatus("beforeResize",0);
    hr=IDXGISwapChain_ResizeBuffers(swap,0,960,450,DXGI_FORMAT_UNKNOWN,0);
    writeStatus("resize",hr);
    if (FAILED(hr)) return 4;
    return paint(variant,1,1,FALSE);
}
static void releaseAll(void) {
    dropTarget();
    writeStatus("beforeRelease",0);
    if (swap) {
        ULONG refs=IDXGISwapChain_Release(swap);
        swap=NULL;
        writeStatus("swapReleased",refs);
    }
    if (immediate) {ID3D11DeviceContext_Release(immediate);immediate=NULL;}
    if (device) {ULONG refs=ID3D11Device_Release(device);device=NULL;writeStatus("deviceReleased",refs);}
    Sleep(150);
    pump();
    DestroyWindow(window);
    pump();
    writeStatus("windowDestroyed",0);
}
/* Offline only. A unique, disposable key under HKCU\Software, independent of the
 * real application's keys. Report only the returned numeric LSTATUS values. */
static void registryProbe(void) {
    char path[]="Software\\ForeverGoM80Offline-0000000000000000";
    ULONGLONG id=((ULONGLONG)GetCurrentProcessId()<<32) | GetTickCount();
    for (int i=0;i<16;++i) path[sizeof(path)-2-i]=hex[(id>>(4*i))&15u];
    HKEY key=NULL;
    DWORD create=0;
    LONG status=RegCreateKeyExA(HKEY_CURRENT_USER,path,0,NULL,REG_OPTION_NON_VOLATILE,
                               KEY_QUERY_VALUE|KEY_SET_VALUE,NULL,&key,&create);
    if (status==ERROR_SUCCESS && create!=REG_CREATED_NEW_KEY) {
        RegCloseKey(key);
        status=ERROR_ALREADY_EXISTS;
    }
    writeStatus("regCreate",(unsigned)status);
    if (status!=ERROR_SUCCESS) return;
    const BYTE sample[4]={0x4d,0x38,0x30,0x09};
    status=RegSetValueExA(key,"Probe",0,REG_BINARY,sample,sizeof(sample));
    writeStatus("regWrite",(unsigned)status);
    if (status==ERROR_SUCCESS) {
        writeStatus("regFlush",(unsigned)RegFlushKey(key));
        writeStatus("regClear",(unsigned)RegDeleteValueA(key,"Probe"));
    }
    LONG removal=RegDeleteKeyA(HKEY_CURRENT_USER,path);
    writeStatus("regDelete",(unsigned)removal);
    RegCloseKey(key);
    HKEY root=NULL;
    status=RegOpenKeyExA(HKEY_CURRENT_USER,"Software",0,KEY_QUERY_VALUE,&root);
    if (status==ERROR_SUCCESS) {
        status=RegFlushKey(root);
        RegCloseKey(root);
    }
    writeStatus("regFinish",(unsigned)status);
}


void entry(void) {
    results=CreateFileW(L"C:\\M80Lab\\result.txt",GENERIC_WRITE,FILE_SHARE_READ,NULL,CREATE_ALWAYS,FILE_ATTRIBUTE_NORMAL,NULL);
    if(results==INVALID_HANDLE_VALUE) ExitProcess(55);
    writeStatus("started",1);
    SetUnhandledExceptionFilter(unhandled);
    WCHAR modeChar[3]={0};
    if (GetEnvironmentVariableW(L"M80_DISPLAY_MODE",modeChar,3)!=1 || modeChar[0]<L'0' || modeChar[0]>L'3') {
        writeStatus("invalidMode",1);
        ExitProcess(56);
    }
    const unsigned mode=(unsigned)(modeChar[0]-L'0');
    writeStatus("labMode",mode);
    HANDLE watchdog=CreateThread(NULL,0,deadline,NULL,0,NULL);
    if (!watchdog) {writeStatus("timerError",GetLastError());ExitProcess(62);}
    CloseHandle(watchdog);
    registryProbe();
    if (mode==1) SetProcessDPIAware();
    int width=mode==1?GetSystemMetrics(SM_CXSCREEN):640;
    int height=mode==1?GetSystemMetrics(SM_CYSCREEN):320;
    if (width<64 || height<64 || width>4096 || height>4096) {writeStatus("window",2);ExitProcess(57);}
    static WNDCLASSW wc;
    wc.lpfnWndProc=events;
    wc.hInstance=GetModuleHandleW(NULL);
    wc.lpszClassName=L"M80DisplayARM64";
    if (!RegisterClassW(&wc)) {writeStatus("register",GetLastError());ExitProcess(1);}
    unsigned status=0;
    for (unsigned variant=0;variant<(mode?1u:2u);variant++) {
        window=CreateWindowExW(0,wc.lpszClassName,L"M80DisplayARM64",WS_POPUP|WS_VISIBLE,mode?0:10,mode?0:10,width,height,NULL,NULL,wc.hInstance,NULL);
        if (!window) {writeStatus("window",GetLastError());ExitProcess(2);}
        ShowWindow(window,SW_SHOW);
        UpdateWindow(window);
        pump();
        if (mode) {Sleep(360);pump();}
        RECT client;
        if (!GetClientRect(window,&client)) {writeStatus("window",GetLastError());ExitProcess(2);}
        writeStatus("winSize",((unsigned)client.right<<16)|((unsigned)client.bottom&0xffff));
        unsigned code=mode>=2?nativeTest(window,mode==3):run(window,variant,mode==1);
        releaseAll();
        writeStatus("cycle",code);
        status|=(code<<(variant*4));
        Sleep(180);
    }
    if (InterlockedCompareExchange(&completed,1,0)) {
        Sleep(INFINITE);
        return;
    }
    writeStatus("finished",status);
    CloseHandle(results);
    ExitProcess(status);
}
