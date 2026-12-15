# Checking permission continuity before shipping

Test each upgrade in a disposable macOS user account. Keep the previous
release installed while establishing the baseline. Never clear a customer’s
privacy settings as part of an update.

## Compare the apps users receive

Run this for each supported pair of signed apps, using a store-delivered
copy for the App Store side. A local sandbox build has a different identifier.
A submission package has not yet been signed by the store.

```sh
make signature-check SIGNATURE_APP_A="/path/to/previous/Perch.app" \
                     SIGNATURE_APP_B="/path/to/candidate/Perch.app"
```

The check verifies each signature against the other app’s designated
requirement. Stop a same-channel rollout on a mismatch. Investigate the team,
bundle identifier and signing requirements before changing the signature.
A match alone cannot prove that macOS will preserve a grant.

Apple describes why the default App Store and Developer ID requirements
differ in [Creating distribution-signed code for macOS](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac).
For a channel change, test both directions. Before adopting custom requirements,
verify that they accept only the intended product and team, and test migration
from already shipped builds. A new requirement cannot rewrite an existing grant.

## Exercise the installed update

1. On the old version, grant access, perch a window showing a changing value
   and switch apps. Verify that the value keeps changing in the copy.
2. Upgrade through the actual channel. Record the versions, macOS release,
   signing check and which permissions were requested. Repeat the live check.
3. Check every applicable row below. Record untested paths explicitly.

| Scenario | Expected behavior |
| --- | --- |
| Direct download updated through Sparkle | No new prompts. Live copy, shortcut and Accessibility still work. |
| App Store update | No new prompts. Live copy and shortcut work without Accessibility. |
| Switch between store and download | If a grant is lost, Setup leads to repair. Only the download asks for Accessibility. |
| Update after denying access | Launch, switch apps and resize windows. No automatic prompt loop. |
| Revoke during capture | On refusal, the affected copy closes and capture retries stop. Returning to Setup remains possible. |
| Settings says on but capture fails | Follow [the recovery steps](guide.md#troubleshooting) using the running app. Verify a new live copy. |
| Setup and Settings open together | Switch apps and click the Dock icon. Setup returns. Close the windows in either order. The last close hides the icon. |

A previous successful frame is remembered locally by versions with recovery
support. Older versions and separate containers may have no such history.
The repair steps must be available even on first launch.
