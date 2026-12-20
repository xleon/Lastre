// Real output of `xcrun simctl list devices -j` and `xcrun simctl runtime list -j` captured on a development Mac
// (Xcode 27.3, with a per-device runtime `iOS-27-2-iPhone19-4`), with the home folder anonymized and the lists shortened.
enum SimctlFixtures {
    static let devices = #"""
{
  "devices": {
    "com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4": [
      {
        "dataPath": "/Users/test/Library/Developer/CoreSimulator/Devices/5A9C1688-442F-43C0-B4CC-7B94D341C86B/data",
        "dataPathSize": 644829184,
        "logPath": "/Users/test/Library/Logs/CoreSimulator/5A9C1688-442F-43C0-B4CC-7B94D341C86B",
        "udid": "5A9C1688-442F-43C0-B4CC-7B94D341C86B",
        "lastUsedAt": "2026-11-29T11:29:39Z",
        "isAvailable": true,
        "logPathSize": 114688,
        "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo",
        "state": "Shutdown",
        "name": "iPhone Duo"
      }
    ],
    "com.apple.CoreSimulator.SimRuntime.iOS-27-3": [
      {
        "dataPath": "/Users/test/Library/Developer/CoreSimulator/Devices/2C515613-484E-44B1-8665-744E1CF29C85/data",
        "dataPathSize": 18337792,
        "logPath": "/Users/test/Library/Logs/CoreSimulator/2C515613-484E-44B1-8665-744E1CF29C85",
        "udid": "2C515613-484E-44B1-8665-744E1CF29C85",
        "isAvailable": true,
        "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro",
        "state": "Shutdown",
        "name": "iPhone 18 Pro"
      },
      {
        "dataPath": "/Users/test/Library/Developer/CoreSimulator/Devices/46259D19-F567-47D0-9582-11E070C0909E/data",
        "dataPathSize": 18337792,
        "logPath": "/Users/test/Library/Logs/CoreSimulator/46259D19-F567-47D0-9582-11E070C0909E",
        "udid": "46259D19-F567-47D0-9582-11E070C0909E",
        "isAvailable": true,
        "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro-Max",
        "state": "Shutdown",
        "name": "iPhone 18 Pro Max"
      }
    ],
    "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [
      {
        "dataPath": "/Users/test/Library/Developer/CoreSimulator/Devices/06838813-FDC3-4EC0-A449-5CB0B212454A/data",
        "dataPathSize": 18337792,
        "logPath": "/Users/test/Library/Logs/CoreSimulator/06838813-FDC3-4EC0-A449-5CB0B212454A",
        "udid": "06838813-FDC3-4EC0-A449-5CB0B212454A",
        "lastUsedAt": "2026-11-28T02:53:07Z",
        "isAvailable": true,
        "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro",
        "state": "Shutdown",
        "name": "iPhone 18 Pro"
      },
      {
        "dataPath": "/Users/test/Library/Developer/CoreSimulator/Devices/B9B1ADE0-3A23-4A49-BCD1-0C78A6E9EA09/data",
        "dataPathSize": 18337792,
        "logPath": "/Users/test/Library/Logs/CoreSimulator/B9B1ADE0-3A23-4A49-BCD1-0C78A6E9EA09",
        "udid": "B9B1ADE0-3A23-4A49-BCD1-0C78A6E9EA09",
        "isAvailable": true,
        "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro-Max",
        "state": "Shutdown",
        "name": "iPhone 18 Pro Max"
      }
    ]
  }
}
"""#

    static let runtimes = #"""
{
  "048B5275-3F4F-4EE9-9727-DA9B18D6AA54" : {
    "build" : "24B8117",
    "deletable" : true,
    "identifier" : "048B5275-3F4F-4EE9-9727-DA9B18D6AA54",
    "kind" : "Patchable Cryptex Disk Image",
    "mountPath" : "\/private\/var\/run\/com.apple.security.cryptexd\/mnt\/com.apple.iPhoneOS.SimulatorRuntime-v24.2.8117.0.UP5eSJ",
    "parentMountPath" : "\/System\/Library\/AssetsV2\/com_apple_MobileAsset_iOSSimulatorRuntime\/7a0695c167683c7fbc650e5913eca65d628b525d.asset\/AssetData",
    "path" : "\/System\/Library\/AssetsV2\/com_apple_MobileAsset_iOSSimulatorRuntime\/7a0695c167683c7fbc650e5913eca65d628b525d.asset\/AssetData",
    "platformIdentifier" : "com.apple.platform.iphonesimulator",
    "runtimeBundlePath" : "\/private\/var\/run\/com.apple.security.cryptexd\/mnt\/com.apple.iPhoneOS.SimulatorRuntime-v24.2.8117.0.UP5eSJ\/Library\/Developer\/CoreSimulator\/Profiles\/Runtimes\/iOS 27.2.simruntime",
    "runtimeIdentifier" : "com.apple.CoreSimulator.SimRuntime.iOS-27-2",
    "signatureState" : "Unknown",
    "sizeBytes" : 8315434484,
    "state" : "Ready",
    "supportedArchitectures" : [
      "arm64"
    ],
    "version" : "27.2"
  },
  "B1F17BAD-CE72-4AED-BE1A-3422079CAE23" : {
    "build" : "24B91016s",
    "deletable" : true,
    "identifier" : "B1F17BAD-CE72-4AED-BE1A-3422079CAE23",
    "kind" : "Patchable Cryptex Disk Image",
    "mountPath" : "\/private\/var\/run\/com.apple.security.cryptexd\/mnt\/com.apple.iPhoneOS.SimulatorRuntime-v24.2.91016.19.QB5SuT",
    "parentMountPath" : "\/System\/Library\/AssetsV2\/com_apple_MobileAsset_iOSSimulatorRuntime\/246a2ca14728178a0982606799e2019b401aeace.asset\/AssetData",
    "path" : "\/System\/Library\/AssetsV2\/com_apple_MobileAsset_iOSSimulatorRuntime\/246a2ca14728178a0982606799e2019b401aeace.asset\/AssetData",
    "platformIdentifier" : "com.apple.platform.iphonesimulator",
    "runtimeBundlePath" : "\/private\/var\/run\/com.apple.security.cryptexd\/mnt\/com.apple.iPhoneOS.SimulatorRuntime-v24.2.91016.19.QB5SuT\/Library\/Developer\/CoreSimulator\/Profiles\/Runtimes\/iOS 27.2.simruntime",
    "runtimeIdentifier" : "com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4",
    "signatureState" : "Unknown",
    "sizeBytes" : 8338867041,
    "state" : "Ready",
    "supportedArchitectures" : [
      "arm64"
    ],
    "version" : "27.2"
  },
  "D4CE826B-A502-4CC5-8FF9-31B7B9B579E3" : {
    "build" : "24C64",
    "deletable" : true,
    "identifier" : "D4CE826B-A502-4CC5-8FF9-31B7B9B579E3",
    "kind" : "Patchable Cryptex Disk Image",
    "mountPath" : "\/private\/var\/run\/com.apple.security.cryptexd\/mnt\/com.apple.iPhoneOS.SimulatorRuntime-v24.3.64.0.0JUtW6",
    "parentMountPath" : "\/System\/Library\/AssetsV2\/com_apple_MobileAsset_iOSSimulatorRuntime\/047d05a8f509e5c1878fc9ed6a8983fb283e77c5.asset\/AssetData",
    "path" : "\/System\/Library\/AssetsV2\/com_apple_MobileAsset_iOSSimulatorRuntime\/047d05a8f509e5c1878fc9ed6a8983fb283e77c5.asset\/AssetData",
    "platformIdentifier" : "com.apple.platform.iphonesimulator",
    "runtimeBundlePath" : "\/private\/var\/run\/com.apple.security.cryptexd\/mnt\/com.apple.iPhoneOS.SimulatorRuntime-v24.3.64.0.0JUtW6\/Library\/Developer\/CoreSimulator\/Profiles\/Runtimes\/iOS 27.3.simruntime",
    "runtimeIdentifier" : "com.apple.CoreSimulator.SimRuntime.iOS-27-3",
    "signatureState" : "Personalized",
    "sizeBytes" : 8931977716,
    "state" : "Ready",
    "supportedArchitectures" : [
      "arm64"
    ],
    "version" : "27.3"
  }
}
"""#
}
