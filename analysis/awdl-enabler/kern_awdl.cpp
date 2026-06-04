//
//  kern_awdl.cpp
//  AWDLEnabler — a minimal Lilu plugin that forces Apple's Broadcom Wi-Fi
//  driver to advertise AWDL + Ranging support, so the native stack creates
//  awdl0 even on a non-genuine card driven by AppleBCMWLANCompanion (BCMC).
//
//  Derived from static RE of BCMC v1.1.0 (see ../FINDINGS.md).
//  The AWDL gate is: AppleBCMWLANChipManagerPCIe::setAWDLSupported(bool).
//  We route it (and setRangingSupport) to always pass `true`.
//
//  THIS IS AN EXPERIMENT SCAFFOLD. It only matters if the firmware behind the
//  chip actually implements AWDL offload (see EXP-2: Apple 43602 firmware swap).
//  Forcing the flag on brcmfmac firmware that lacks AWDL may fault — that is the
//  cheap signal EXP-1 is designed to capture.
//
//  Build against the Lilu SDK (https://github.com/acidanthera/Lilu) like any
//  other Lilu plugin (e.g. clone the WhateverGreen build setup and swap sources).
//

#include <Headers/plugin_start.hpp>
#include <Headers/kern_api.hpp>
#include <Headers/kern_patcher.hpp>

// Mangled symbols recovered from BCMC / Apple's AppleBCMWLANCore:
//   _ZN27AppleBCMWLANChipManagerPCIe16setAWDLSupportedEb   -> setAWDLSupported(bool)
//   _ZN27AppleBCMWLANChipManagerPCIe17setRangingSupportEb  -> setRangingSupport(bool)
static const char *kSetAWDLSupported  = "_ZN27AppleBCMWLANChipManagerPCIe16setAWDLSupportedEb";
static const char *kSetRangingSupport = "_ZN27AppleBCMWLANChipManagerPCIe17setRangingSupportEb";

// These live in Apple's AppleBCMWLANCore kext (loaded as the bus/core driver
// once BCMC's injected personality binds). We hook by kext, not by kernel.
static const char *kCoreKextId   = "com.apple.driver.AppleBCMWLANCore";
static const char *kCorePaths[]  = {
    "/System/Library/Extensions/IO80211FamilyV2.kext/Contents/PlugIns/AppleBCMWLANCore.kext/Contents/MacOS/AppleBCMWLANCore"
};

// Trampolines to the originals.
static void (*org_setAWDLSupported)(void *, bool)  = nullptr;
static void (*org_setRangingSupport)(void *, bool) = nullptr;

// Forced-true replacements.
static void my_setAWDLSupported(void *self, bool supported) {
    DBGLOG("awdl", "setAWDLSupported(%d) -> forcing true", supported);
    if (org_setAWDLSupported) org_setAWDLSupported(self, true);
}
static void my_setRangingSupport(void *self, bool supported) {
    DBGLOG("awdl", "setRangingSupport(%d) -> forcing true", supported);
    if (org_setRangingSupport) org_setRangingSupport(self, true);
}

static KernelPatcher::KextInfo kextList[] = {
    { kCoreKextId, kCorePaths, 1, {true}, {}, KernelPatcher::KextInfo::Unloaded },
};

static void processKext(void *, KernelPatcher &patcher, size_t index,
                        mach_vm_address_t address, size_t size) {
    // idiomatic Lilu: compare against the loadIndex Lilu stamped on our KextInfo
    if (kextList[0].loadIndex != index)
        return;

    KernelPatcher::RouteRequest requests[] = {
        { kSetAWDLSupported,  my_setAWDLSupported,  org_setAWDLSupported  },
        { kSetRangingSupport, my_setRangingSupport, org_setRangingSupport },
    };

    if (!patcher.routeMultiple(index, requests, address, size))
        SYSLOG("awdl", "failed to route AWDL setters: 0x%x", patcher.getError());
    else
        SYSLOG("awdl", "AWDL + Ranging gate forced ON");
    patcher.clearError();
}

PluginConfiguration ADDPR(config) {
    KernelVersion::Sonoma,           // min: macOS 14
    KernelVersion::Sequoia + 1,      // max (adjust as the stack moves)
    LiluAPI::AllowNormal,
    nullptr, 0,
    nullptr, 0,
    nullptr, 0,
    KernelVersion::Sonoma,
    KernelVersion::Sequoia,
    []() {
        lilu.onKextLoadForce(kextList, 1, processKext, nullptr);
    }
};
