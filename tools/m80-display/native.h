/* Included by display.c. Offline, self-owned surface only. Never loaded into another process.
 * Requires the official Khronos Vulkan headers. Resolve the Wine API using only public entry points. */
#define VK_USE_PLATFORM_WIN32_KHR
#define VK_NO_PROTOTYPES
#include <vulkan/vulkan.h>

void *memset(void *dst, int c, size_t n) {
    volatile unsigned char *p = dst;
    for (size_t i = 0; i < n; ++i) p[i] = (unsigned char)c;
    return dst;
}
void *memcpy(void *dst, const void *src, size_t n) {
    unsigned char *out = dst;
    const unsigned char *in = src;
    for (size_t i = 0; i < n; ++i) out[i] = in[i];
    return dst;
}

static int acceptable(VkResult r) {return r == VK_SUCCESS || r == VK_SUBOPTIMAL_KHR;}
static unsigned nativeTest(HWND hwnd, BOOL lifecycle) {
    HMODULE dll = LoadLibraryW(L"vulkan-1.dll");
    if (!dll) {writeStatus("vkLoad",GetLastError());return 11;}
    PFN_vkGetInstanceProcAddr get = (PFN_vkGetInstanceProcAddr)GetProcAddress(dll,"vkGetInstanceProcAddr");
    if (!get) {writeStatus("vkLoad",GetLastError());return 12;}
    VkInstance instance=VK_NULL_HANDLE;
    VkDevice dev=VK_NULL_HANDLE;
    VkSurfaceKHR surface=VK_NULL_HANDLE;
    VkSwapchainKHR chain=VK_NULL_HANDLE;
    VkCommandPool pool=VK_NULL_HANDLE;
    VkFence fence=VK_NULL_HANDLE;
    VkSemaphore sem=VK_NULL_HANDLE;
    VkImageView imageView=VK_NULL_HANDLE;
    VkQueue queue=VK_NULL_HANDLE;
    VkResult r;
    unsigned rc=13;
#define INST(name) PFN_vk##name name=(PFN_vk##name)get(instance,"vk"#name); \
    if (!name) {writeStatus("vkProc",__LINE__);return 14;}
#define DEV(name) PFN_vk##name name=(PFN_vk##name)GetDeviceProcAddr(dev,"vk"#name); \
    if (!name) {writeStatus("vkProc",__LINE__);return 15;}
#define STEP(tag,call) do {writeStatus(tag,0x7fffffffu); r=(call);writeStatus(tag,(unsigned)r); \
    if (!acceptable(r)) goto done;} while(0)
    INST(CreateInstance)
    VkApplicationInfo ai={.sType=VK_STRUCTURE_TYPE_APPLICATION_INFO,.pApplicationName="M80 display test",.apiVersion=VK_API_VERSION_1_1};
    const char *exts[]={VK_KHR_SURFACE_EXTENSION_NAME,VK_KHR_WIN32_SURFACE_EXTENSION_NAME};
    VkInstanceCreateInfo ic={.sType=VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,.pApplicationInfo=&ai,
        .enabledExtensionCount=2,.ppEnabledExtensionNames=exts};
    r=CreateInstance(&ic,NULL,&instance);
    writeStatus("vkInstance",(unsigned)r);
    if (r) return 16;
    INST(DestroyInstance)
    INST(EnumeratePhysicalDevices)
    INST(CreateWin32SurfaceKHR)
    INST(DestroySurfaceKHR)
    INST(GetPhysicalDeviceQueueFamilyProperties)
    INST(GetPhysicalDeviceSurfaceSupportKHR)
    INST(GetPhysicalDeviceSurfaceCapabilitiesKHR)
    INST(GetPhysicalDeviceSurfaceFormatsKHR)
    INST(CreateDevice)
    INST(GetDeviceProcAddr)
    const VkWin32SurfaceCreateInfoKHR win={.sType=VK_STRUCTURE_TYPE_WIN32_SURFACE_CREATE_INFO_KHR,
        .hinstance=GetModuleHandleW(NULL),.hwnd=hwnd};
    STEP("vkSurface",CreateWin32SurfaceKHR(instance,&win,NULL,&surface));
    static VkPhysicalDevice devices[8];
    static VkQueueFamilyProperties queues[32];
    uint32_t ndev=8, family=UINT32_MAX;
    VkPhysicalDevice physical=VK_NULL_HANDLE;
    STEP("vkGPUs",EnumeratePhysicalDevices(instance,&ndev,devices));
    for (uint32_t d=0;d<ndev && !physical;d++) {
        uint32_t count=32;
        GetPhysicalDeviceQueueFamilyProperties(devices[d],&count,queues);
        for (uint32_t q=0;q<count;++q) {
            VkBool32 supported=VK_FALSE;
            if ((queues[q].queueFlags&VK_QUEUE_GRAPHICS_BIT) && queues[q].queueCount &&
                GetPhysicalDeviceSurfaceSupportKHR(devices[d],q,surface,&supported)==VK_SUCCESS && supported) {
                physical=devices[d];family=q;break;
            }
        }
    }
    if (!physical) {writeStatus("vkUnsupported",1);goto done;}
    VkSurfaceCapabilitiesKHR cap={0};
    STEP("vkCaps",GetPhysicalDeviceSurfaceCapabilitiesKHR(physical,surface,&cap));
    static VkSurfaceFormatKHR formats[64];
    uint32_t fmtCount=64;
    STEP("vkFormats",GetPhysicalDeviceSurfaceFormatsKHR(physical,surface,&fmtCount,formats));
    VkSurfaceFormatKHR fmt={.format=VK_FORMAT_UNDEFINED};
    for (uint32_t i=0;i<fmtCount;++i) {
        if (formats[i].format==VK_FORMAT_UNDEFINED && fmtCount==1) {
            fmt=formats[i];fmt.format=VK_FORMAT_B8G8R8A8_UNORM;
        }
        if (formats[i].format==VK_FORMAT_R8G8B8A8_UNORM || formats[i].format==VK_FORMAT_B8G8R8A8_UNORM) {
            fmt=formats[i];if (fmt.format==VK_FORMAT_B8G8R8A8_UNORM) break;
        }
    }
    if (fmt.format==VK_FORMAT_UNDEFINED) {writeStatus("vkUnsupported",2);goto done;}
    writeStatus("vkFormat",fmt.format);
    const float weight=1.0f;
    VkDeviceQueueCreateInfo qc={.sType=VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,.queueFamilyIndex=family,
        .queueCount=1,.pQueuePriorities=&weight};
    const char *dext=VK_KHR_SWAPCHAIN_EXTENSION_NAME;
    VkDeviceCreateInfo dc={.sType=VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,.queueCreateInfoCount=1,.pQueueCreateInfos=&qc,
        .enabledExtensionCount=1,.ppEnabledExtensionNames=&dext};
    STEP("vkDevice",CreateDevice(physical,&dc,NULL,&dev));
    DEV(DestroyDevice)
    DEV(DeviceWaitIdle)
    DEV(GetDeviceQueue)
    DEV(CreateSwapchainKHR)
    DEV(GetSwapchainImagesKHR)
    DEV(AcquireNextImageKHR)
    DEV(DestroySwapchainKHR)
    DEV(CreateCommandPool)
    DEV(AllocateCommandBuffers)
    DEV(BeginCommandBuffer)
    DEV(EndCommandBuffer)
    DEV(ResetCommandBuffer)
    DEV(DestroyCommandPool)
    DEV(CmdPipelineBarrier)
    DEV(CmdClearColorImage)
    DEV(CreateSemaphore)
    DEV(DestroySemaphore)
    DEV(CreateFence)
    DEV(ResetFences)
    DEV(WaitForFences)
    DEV(DestroyFence)
    DEV(CreateImageView)
    DEV(DestroyImageView)
    DEV(QueueSubmit)
    DEV(QueuePresentKHR)
    GetDeviceQueue(dev,family,0,&queue);
    VkExtent2D size=cap.currentExtent;
    RECT client;
    if (!GetClientRect(hwnd,&client)) {writeStatus("vkUnsupported",3);goto done;}
    if (size.width==UINT32_MAX) {
        size.width=(uint32_t)client.right;
        size.height=(uint32_t)client.bottom;
    }
    writeStatus("vkSize",(size.width<<16)|(size.height&0xffffu));
    if (!size.width || !size.height || size.width>4096 || size.height>4096 ||
        size.width<cap.minImageExtent.width || size.width>cap.maxImageExtent.width ||
        size.height<cap.minImageExtent.height || size.height>cap.maxImageExtent.height) {
        writeStatus("vkUnsupported",4);goto done;
    }
    uint32_t n=cap.minImageCount+1;
    if (cap.maxImageCount && n>cap.maxImageCount) n=cap.maxImageCount;
    VkImageUsageFlags usage=VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
    if (!lifecycle) usage|=VK_IMAGE_USAGE_TRANSFER_DST_BIT;
    if ((cap.supportedUsageFlags&usage)!=usage || !cap.supportedCompositeAlpha) {
        writeStatus("vkUnsupported",5);goto done;
    }
    VkSwapchainCreateInfoKHR sci={.sType=VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,.surface=surface,
        .minImageCount=n,.imageFormat=fmt.format,.imageColorSpace=fmt.colorSpace,.imageExtent=size,.imageArrayLayers=1,
        .imageUsage=usage,.imageSharingMode=VK_SHARING_MODE_EXCLUSIVE,.preTransform=cap.currentTransform,
        .compositeAlpha=(VkCompositeAlphaFlagBitsKHR)(cap.supportedCompositeAlpha&(~cap.supportedCompositeAlpha+1u)),
        .presentMode=VK_PRESENT_MODE_FIFO_KHR,.clipped=VK_TRUE};
    STEP("vkCreate",CreateSwapchainKHR(dev,&sci,NULL,&chain));
    static VkImage images[16];
    n=16;
    STEP("vkImages",GetSwapchainImagesKHR(dev,chain,&n,images));
    if (!n || n>16) {writeStatus("vkUnsupported",6);goto done;}
    writeStatus("vkCount",n);
    VkImageSubresourceRange range={VK_IMAGE_ASPECT_COLOR_BIT,0,1,0,1};
    VkImageViewCreateInfo vi={.sType=VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,.image=images[0],
        .viewType=VK_IMAGE_VIEW_TYPE_2D,.format=fmt.format,.subresourceRange=range};
    STEP("vkView",CreateImageView(dev,&vi,NULL,&imageView));
    if (lifecycle) {rc=0;goto done;}

    VkCommandPoolCreateInfo pc={.sType=VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
        .flags=VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT,.queueFamilyIndex=family};
    STEP("vkPool",CreateCommandPool(dev,&pc,NULL,&pool));
    VkCommandBuffer cmd;
    VkCommandBufferAllocateInfo ac={.sType=VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
        .commandPool=pool,.level=VK_COMMAND_BUFFER_LEVEL_PRIMARY,.commandBufferCount=1};
    STEP("vkBuffer",AllocateCommandBuffers(dev,&ac,&cmd));
    VkFenceCreateInfo fc={.sType=VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
    VkSemaphoreCreateInfo sc={.sType=VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO};
    STEP("vkFence",CreateFence(dev,&fc,NULL,&fence));
    STEP("vkSemaphore",CreateSemaphore(dev,&sc,NULL,&sem));
    for (unsigned i=0;i<6;i++) {
        uint32_t index=UINT32_MAX;
        pump();
        STEP("vkAcquire",AcquireNextImageKHR(dev,chain,2500000000ull,sem,VK_NULL_HANDLE,&index));
        if (index>=n) {writeStatus("vkUnsupported",7);goto done;}
        VkCommandBufferBeginInfo bc={.sType=VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
            .flags=VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT};
        STEP("vkBegin",BeginCommandBuffer(cmd,&bc));
        VkImageMemoryBarrier b={.sType=VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER,
            .dstAccessMask=VK_ACCESS_TRANSFER_WRITE_BIT,.oldLayout=VK_IMAGE_LAYOUT_UNDEFINED,
            .newLayout=VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,.srcQueueFamilyIndex=VK_QUEUE_FAMILY_IGNORED,
            .dstQueueFamilyIndex=VK_QUEUE_FAMILY_IGNORED,.image=images[index],.subresourceRange=range};
        CmdPipelineBarrier(cmd,VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT,VK_PIPELINE_STAGE_TRANSFER_BIT,0,0,NULL,0,NULL,1,&b);
        VkClearColorValue color;
        for (unsigned j=0;j<4;j++) color.float32[j]=colors[i/2][j];
        CmdClearColorImage(cmd,images[index],VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,&color,1,&range);
        b.srcAccessMask=VK_ACCESS_TRANSFER_WRITE_BIT;b.dstAccessMask=0;
        b.oldLayout=VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;b.newLayout=VK_IMAGE_LAYOUT_PRESENT_SRC_KHR;
        CmdPipelineBarrier(cmd,VK_PIPELINE_STAGE_TRANSFER_BIT,VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT,0,0,NULL,0,NULL,1,&b);
        STEP("vkEnd",EndCommandBuffer(cmd));
        VkPipelineStageFlags stage=VK_PIPELINE_STAGE_TRANSFER_BIT;
        VkSubmitInfo submit={.sType=VK_STRUCTURE_TYPE_SUBMIT_INFO,.commandBufferCount=1,.pCommandBuffers=&cmd,
            .waitSemaphoreCount=1,.pWaitSemaphores=&sem,.pWaitDstStageMask=&stage};
        STEP("vkSubmit",QueueSubmit(queue,1,&submit,fence));
        STEP("vkWait",WaitForFences(dev,1,&fence,VK_TRUE,3000000000ull));
        VkPresentInfoKHR present={.sType=VK_STRUCTURE_TYPE_PRESENT_INFO_KHR,.swapchainCount=1,
            .pSwapchains=&chain,.pImageIndices=&index};
        STEP("vkPresent",QueuePresentKHR(queue,&present));
        STEP("vkIdle",DeviceWaitIdle(dev));
        STEP("vkReset",ResetFences(dev,1,&fence));
        STEP("vkReuse",ResetCommandBuffer(cmd,0));
        Sleep(220);
    }
    rc=0;
done:
    if (dev) {
        writeStatus("vkStop",0x7fffffffu);
        r=DeviceWaitIdle(dev);
        writeStatus("vkStop",(unsigned)r);
        if (r) rc=17;
        if (fence) DestroyFence(dev,fence,NULL);
        if (sem) DestroySemaphore(dev,sem,NULL);
        if (pool) DestroyCommandPool(dev,pool,NULL);
        if (imageView) DestroyImageView(dev,imageView,NULL);
        if (chain) {
            writeStatus("vkDestroy",0x7fffffffu);
            DestroySwapchainKHR(dev,chain,NULL);
            writeStatus("vkDestroy",0);
        }
        writeStatus("vkClose",0x7fffffffu);
        DestroyDevice(dev,NULL);
    }
    if (surface) DestroySurfaceKHR(instance,surface,NULL);
    DestroyInstance(instance,NULL);
    writeStatus("vkClose",0);
    return rc;
#undef STEP
#undef INST
#undef DEV
}
