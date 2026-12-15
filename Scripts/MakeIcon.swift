import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("Usage: MakeIcon.swift <iconset> <output.icns>\n".utf8))
    exit(64)
}
let source = URL(fileURLWithPath: arguments[1], isDirectory: true)
let destination = URL(fileURLWithPath: arguments[2])

func header(_ type: String, byteCount: Int) -> Data {
    let size = UInt32(byteCount + 8)
    var result = Data(type.utf8)
    result.append(contentsOf: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: size >> $0) })
    return result
}

let images = [
    (16, "", "icp4"), (32, "", "icp5"), (128, "", "ic07"), (256, "", "ic08"), (512, "", "ic09"),
    (16, "@2x", "ic11"), (32, "@2x", "ic12"), (128, "@2x", "ic13"), (256, "@2x", "ic14"), (512, "@2x", "ic10")
]
var body = Data()
for (size, scale, type) in images {
    let png = try Data(contentsOf: source.appendingPathComponent("icon_\(size)x\(size)\(scale).png"))
    body.append(header(type, byteCount: png.count))
    body.append(png)
}
var icns = header("icns", byteCount: body.count)
icns.append(body)
try icns.write(to: destination)
