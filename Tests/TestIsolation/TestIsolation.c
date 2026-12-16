#include "TestIsolation.h"
#include <mach/mach.h>
#include <sandbox.h>
#include <servers/bootstrap.h>
#include <stdio.h>
#include <unistd.h>

// The test bundle loads before XCTest or Swift Testing selects any tests.
// Keep this out of the app and refuse to run if the OS cannot isolate us.
static const char policy[] =
    "(version 1)"
    "(allow default)"
    "(deny appleevent-send process-exec)"
    "(deny mach-lookup"
    " (global-name-regex #\"^com[.]apple[.]windowserver[.]\")"
    " (global-name \"com.apple.coreservices.launchservicesd\"))";

// Require an explicit refusal. An absent service does not prove isolation.
static bool denied(const char *service) {
    mach_port_t port = MACH_PORT_NULL;
    kern_return_t result = bootstrap_look_up(bootstrap_port, service, &port);
    if (result == KERN_SUCCESS) mach_port_deallocate(mach_task_self(), port);
    return result == BOOTSTRAP_NOT_PRIVILEGED;
}

bool testDesktopAccessDenied(void) {
    return denied("com.apple.windowserver.active") && denied("com.apple.coreservices.launchservicesd");
}

__attribute__((constructor))
static void isolateTests(void) {
    // macOS has deprecated the in-process sandbox API. Fail closed if a
    // future runtime removes support rather than falling back to a GUI run.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    int status = sandbox_init(policy, 0, NULL);
#pragma clang diagnostic pop
    if (status != 0 || !testDesktopAccessDenied()) {
        fputs("Cannot isolate Perch tests from the desktop. Stopping.\n", stderr);
        _exit(1);
    }
}
