# SevenSeas reference handoff

**Target** iPhone14,5, iOS 17.0 (21A329). Ghidra 12.1.4. The reference package is `xyz.cypwn.tethera` 1.3.0k, 4,087,348 bytes, SHA-256 `73e9511eff80a95b9144bc3d39e69fa665043ac89d1ca564d597233f235c233b`. Its metadata identifies a modified CyPwn distribution. All addresses below are unslid arm64e addresses. The tweak dylibs have base zero. The executables have base `0x100000000`.

## VERIFIED STATIC

| Function or instruction | Observation |
| --- | --- |
| `wifid 0x100180450–0x100180460` | Starts service on downstream `ap1` with a null external name, mode 201 and bridge type 302. |
| `Tethera.dylib 0x43D4` → `0x50B4` | The tweak loads into `misd` and wraps `xpc_dictionary_get_string`. Reads the original value first. |
| `Tethera.dylib 0x5100`, `0x5128` | Matches the outer `extName` lookup and requires an `interfaceParam` dictionary. The wrapper inspects the shape of the message and returns the selected name to the reader. The original wire message can still omit the name. |
| `Tethera.dylib 0x5258`, `0x55A0`, `0x5624` | In strict Wi-Fi mode an IPv4 record for `en0` selects that name. With no such record it selects the nonexistent `tethera-nowifi`. The fallback-enabled path through `0x58D8` consults `0x5B20` for a usable address and can preserve the stock answer. |
| `misd 0x10000595C`, `0x100005974`, `0x100005A08` | Apple reads outer `extName`, reads nested downstream `interfaceName`, then passes both into `0x1000072E8`, which validates a named upstream via `if_nametoindex`. |
| `tetherad 0x1000930CC` | Start issues Netrb global state `0x3FF` through `0x1000853C8`, then MobileWiFi MIS state 1 through `0x10008634C`. A second-stage failure rolls back with `0x3FE` and 0. |
| `TetheraWiFi.dylib 0x585C`, `0x5688` | Remembers primary rank by BSD interface name. When its override is active, changes requested rank 3 to 0. The saved request can be restored. |
| `TetheraWiFi.dylib 0x5A28` | Inspects `Apple80211Set(handle, 0x19, 1, config, …)`. Its channel option allows 1, 6 or 11 only when Apple already proposed channel 1–14. A rejected modified configuration is retried with the original. |
| `tetherad 0x10000F624` → `0x10001908C` | A drop just after starting in Wi-Fi mode records `wifi-dropped` and queues a handler that turns Netrb and MIS off and releases forwarding. |
| `tetherad 0x10000BFD4`, `0x10000C174`, `0x10000C080` | Distinct paths for Wi-Fi loss, Wi-Fi return and a restart that still selected cellular. |

## INFERRED

Changing the external name can select the sharing uplink when the station connection survives. The rank adjustment addresses a separate symptom, where the phone still has Wi-Fi but prefers another route for its own traffic. The observed loss of the `en0` address on this phone is consistent with a station disconnect. Stock `wifid 0x1000D0804` checks the concurrent role and can disconnect at `0x1000D085C` with reason `0x3EF`. Additional MIS disconnect sites are `0x10012DFF0` and `0x10012EEF0`. No traced Tethera path established that it sets driver feature `0x46` or `0x3F`.

## NEEDS DEVICE TEST

Compare the same upstream router and channel in a stock and a Wi-Fi-sharing run. Record upstream channel/width before starting, actual hotspot channel, `misd`'s published `ExternalInterfaces`, and the `en0`, `ap1` and `bridge100` transitions. Capture `MIS Channel Selection`, `forceDisconnectInfra` and the role-check messages if the station drops. With cellular off and alternate connections on the test client disabled, request an uncached resource from a hotspot client. Correlate that request with the upstream router or a server reachable only on the upstream LAN. Phone-originated traffic by itself cannot verify forwarding.
