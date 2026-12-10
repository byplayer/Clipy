//
//  BundleExtensions.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/03/29.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Foundation

extension Bundle {
    var appName: String? {
        guard let name = infoDictionary?["CFBundleName"] as? String else { return nil }
        #if DEBUG
        return name + "DEBUG"
        #else
        return name
        #endif
    }

    var appVersion: String? {
        #if CLIPY_FORK
        return forkAppVersion
        #else
        return infoDictionary?["CFBundleShortVersionString"] as? String
        #endif
    }
}

#if CLIPY_FORK
// MARK: - Fork: Version
extension Bundle {
    /// `<upstream version>+<fork version>`, e.g. `1.4.1+fork.1`. The fork part comes from
    /// `ClipyForkVersion` in Info.plist, which is set by `CLIPY_FORK_VERSION` in Fork.xcconfig.
    var forkAppVersion: String? {
        guard let version = infoDictionary?["CFBundleShortVersionString"] as? String else { return nil }
        guard let forkVersion = infoDictionary?["ClipyForkVersion"] as? String, !forkVersion.isEmpty else {
            return version
        }
        return "\(version)+\(forkVersion)"
    }
}
#endif
