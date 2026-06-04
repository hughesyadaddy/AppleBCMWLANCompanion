//
//  BCMCompanionAWDL.cpp
//  Lilu companion for AppleBCMWLANCompanion (BCMC) rootless Wi-Fi/BT experiments.
//
//  Wi-Fi:
//    Track A (BCM43602): boot-arg -bcawdl43602 → AWDL gate only (no Hashstore bypass).
//    Track B (BCM4388):  default → AWDL gate + AppleBCMWLANCore verification bypass.
//
//  Bluetooth (boot-arg -bccontbt):
//    Userspace-patches /usr/sbin/bluetoothd FindTransportType so an unknown board-id
//    (a hackintosh SMBIOS not in Apple's UART/USB tables) returns USB transport
//    instead of defaulting to PCIe. Derived from macOS 15.6.1 (24G90) x86_64 bluetoothd:
//      0x1217ae  bb 07 00 00 00   movl $0x7,%ebx   ; PCIe transport (=7)
//      0x1217b3  eb 25            jmp  ...
//    Patch: 07 -> 00 (USB transport = 0).
//    NOTE: this is the version-fragile gate. Verify/re-derive per build with
//    scripts/derive-bt-transport-patch.sh. Vendor/chipset opcode patches remain
//    BlueToolFixup's maintained job — this only covers the transport default.
//

#include <IOKit/IOReturn.h>
#include <Headers/kern_api.hpp>
#include <Headers/kern_user.hpp>
#include <Headers/plugin_start.hpp>

static const char *bootargOff[]   = { "-bcawdloff" };
static const char *bootargDebug[] = { "-bcawdldbg" };

static bool track43602 = false;
static bool securityPassthrough = false;

// --- AppleBCMWLANCore (Track B verification bypass) ---
using tCoreMethod = IOReturn (*)(void *);

static tCoreMethod orgPopulateRequestedFiles = nullptr;
static tCoreMethod orgGenerateVerifyImages = nullptr;
static tCoreMethod orgConfigureSecurityParams = nullptr;

static IOReturn wrapPopulateRequestedFiles(void *that) {
	return kIOReturnSuccess;
}

static IOReturn wrapGenerateVerifyImages(void *that) {
	return kIOReturnSuccess;
}

static IOReturn wrapConfigureSecurityParams(void *that) {
	if (securityPassthrough && orgConfigureSecurityParams)
		return orgConfigureSecurityParams(that);
	return kIOReturnSuccess;
}

// --- AppleBCMWLANChipManagerPCIe (AWDL gate, both tracks) ---
static void (*orgSetAWDLSupported)(void *, bool) = nullptr;
static void (*orgSetRangingSupport)(void *, bool) = nullptr;

static void wrapSetAWDLSupported(void *self, bool supported) {
	if (checkKernelArgument(bootargDebug[0]))
		SYSLOG("bcawdl", "setAWDLSupported(%d) -> true", supported);
	if (orgSetAWDLSupported)
		orgSetAWDLSupported(self, true);
}

static void wrapSetRangingSupport(void *self, bool supported) {
	if (checkKernelArgument(bootargDebug[0]))
		SYSLOG("bcawdl", "setRangingSupport(%d) -> true", supported);
	if (orgSetRangingSupport)
		orgSetRangingSupport(self, true);
}

static KernelPatcher::KextInfo CoreKextInfo[] {
	{ "com.apple.driver.AppleBCMWLANCoreMac" }
};

static void processCore(KernelPatcher &patcher, size_t id, mach_vm_address_t, size_t) {
	KernelPatcher::RouteRequest awdlRoutes[] {
		{ "__ZN27AppleBCMWLANChipManagerPCIe16setAWDLSupportedEb", wrapSetAWDLSupported, orgSetAWDLSupported },
		{ "__ZN27AppleBCMWLANChipManagerPCIe17setRangingSupportEb", wrapSetRangingSupport, orgSetRangingSupport },
	};

	if (patcher.routeMultiple(id, awdlRoutes))
		SYSLOG("bcawdl", "AWDL + ranging gates forced ON");
	else
		SYSLOG("bcawdl", "failed AWDL gate routes: 0x%x", patcher.getError());
	patcher.clearError();

	if (track43602)
		return;

	KernelPatcher::RouteRequest secRoutes[] {
		{ "__ZN16AppleBCMWLANCore22populateRequestedFilesEv", wrapPopulateRequestedFiles, orgPopulateRequestedFiles },
		{ "__ZN16AppleBCMWLANCore20generateVerifyImagesEv", wrapGenerateVerifyImages, orgGenerateVerifyImages },
		{ "__ZN16AppleBCMWLANCore23configureSecurityParamsEv", wrapConfigureSecurityParams, orgConfigureSecurityParams },
	};

	if (patcher.routeMultiple(id, secRoutes))
		SYSLOG("bcawdl", "AppleBCMWLANCore verification bypass installed (4388)");
	else
		SYSLOG("bcawdl", "failed verification bypass routes: 0x%x", patcher.getError());
	patcher.clearError();
}

// --- Bluetooth: force USB transport for unknown board-id (boot-arg -bccontbt) ---
//
// x86_64 bluetoothd FindTransportType PCIe-default return (verified 24G90):
//   bb 07 00 00 00   movl $0x7,%ebx   (PCIe)
//   eb 25            jmp  epilogue
// Replace the immediate 0x07 (PCIe) with 0x00 (USB). The trailing `eb 25` keeps
// the find unique within the function. Re-derive per build if it stops matching.
static const uint8_t kBtTransportFind[]    = { 0xBB, 0x07, 0x00, 0x00, 0x00, 0xEB, 0x25 };
static const uint8_t kBtTransportReplace[] = { 0xBB, 0x00, 0x00, 0x00, 0x00, 0xEB, 0x25 };

static UserPatcher::BinaryModPatch btTransportPatch {
	CPU_TYPE_X86_64,
	0,
	kBtTransportFind,
	kBtTransportReplace,
	sizeof(kBtTransportFind),
	0,
	1,
	UserPatcher::FileSegment::SegmentTextText,
	0
};

#define BLUETOOTHD_PATH "/usr/sbin/bluetoothd"

static UserPatcher::BinaryModInfo btBinaryMod {
	BLUETOOTHD_PATH,
	&btTransportPatch,
	1,
	0, 0, 0, 0
};

static UserPatcher::ProcInfo btProc {
	BLUETOOTHD_PATH,
	static_cast<uint32_t>(sizeof(BLUETOOTHD_PATH) - 1),
	1
};

static void onBluetoothd(void *, UserPatcher &, vm_map_t, const char *path, size_t) {
	if (checkKernelArgument(bootargDebug[0]))
		SYSLOG("bcawdl", "bluetoothd transport patch applied to %s", path);
}

static void pluginStart() {
	track43602 = checkKernelArgument("-bcawdl43602");
	if (checkKernelArgument("-bcawdlsec"))
		securityPassthrough = true;

	lilu.onKextLoadForce(CoreKextInfo, 1, [](void *, KernelPatcher &p, size_t id, mach_vm_address_t slide, size_t size) {
		processCore(p, id, slide, size);
	});

	if (checkKernelArgument("-bccontbt")) {
		lilu.onProcLoad(&btProc, 1, onBluetoothd, nullptr, &btBinaryMod, 1);
		SYSLOG("bcawdl", "registered bluetoothd USB-transport patch (-bccontbt)");
	}
}

PluginConfiguration ADDPR(config) = {
	xStringify(PRODUCT_NAME),
	parseModuleVersion(xStringify(MODULE_VERSION)),
	LiluAPI::AllowNormal,
	bootargOff, 1,
	bootargDebug, 1,
	nullptr, 0,
	KernelVersion::Monterey,
	KernelVersion::Tahoe,
	pluginStart
};
