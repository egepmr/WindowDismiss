// Copyright (C) 2026 egepmr
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
func chunk(_ id:String,_ data:Data) -> Data {
    var length = UInt32(data.count+8).bigEndian
    return Data(id.utf8) + withUnsafeBytes(of:&length){Data($0)} + data
}
var contents = Data()
for (n,normal,retina) in [(16,"icp4","ic11"),(32,"icp5","ic12"),(128,"ic07","ic13"),(256,"ic08","ic14"),(512,"ic09","ic10")] {
    for (suffix,id) in [("",normal),("@2x",retina)] {
        let path = CommandLine.arguments[1]+"/icon_\(n)x\(n)\(suffix).png"
        contents += chunk(id,try Data(contentsOf:URL(fileURLWithPath:path)))
    }
}
try chunk("icns",contents).write(to:URL(fileURLWithPath:"WindowDismiss.icns"))
