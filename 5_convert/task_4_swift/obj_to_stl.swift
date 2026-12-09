import Foundation

struct InvalidOBJ: Error, CustomStringConvertible {
    let line: Int
    let reason: String

    var description: String { "Line \(line): \(reason)" }
}

struct Vector {
    let x: Double
    let y: Double
    let z: Double

    private var largestComponent: Double { max(abs(x), abs(y), abs(z)) }

    func divided(by divisor: Double) -> Vector {
        Vector(x: x / divisor, y: y / divisor, z: z / divisor)
    }

    static func - (left: Vector, right: Vector) -> Vector {
        Vector(x: left.x - right.x, y: left.y - right.y, z: left.z - right.z)
    }

    func direction(from origin: Vector) -> Vector {
        let difference = self - origin
        let edge = difference.largestComponent.isFinite
            ? difference : self.divided(by: 2) - origin.divided(by: 2)
        let scale = edge.largestComponent
        return scale == 0 ? edge : edge.divided(by: scale)
    }

    func cross(_ other: Vector) -> Vector {
        Vector(x: y * other.z - z * other.y,
               y: z * other.x - x * other.z,
               z: x * other.y - y * other.x)
    }

    var unit: Vector? {
        let scale = largestComponent
        guard scale > 0, x.isFinite, y.isFinite, z.isFinite else { return nil }
        let scaled = divided(by: scale)
        return scaled.divided(by: hypot(hypot(scaled.x, scaled.y), scaled.z))
    }

    var stl: String {
        [x, y, z].map { value in
            if value == 0 { return "0" }
            let text = String(value)
            return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
        }.joined(separator: " ")
    }
}

func coordinate(_ token: Substring) -> Double? {
    guard token.allSatisfy({ "0123456789.+-eE".contains($0) }),
          let value = Double(token), value.isFinite else { return nil }
    return value
}

func convert(_ obj: String) throws -> String {
    var vertices: [Vector] = []
    var stl = "solid model\n"
    let text = obj.replacingOccurrences(of: "\r\n", with: "\n")
    for (offset, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
        let number = offset + 1
        let fields = line.split(whereSeparator: \.isWhitespace)
        guard let kind = fields.first, !kind.hasPrefix("#") else { continue }
        switch kind {
        case "v":
            guard fields.count == 4, let x = coordinate(fields[1]),
                  let y = coordinate(fields[2]), let z = coordinate(fields[3]) else {
                throw InvalidOBJ(line: number, reason: "expected three finite coordinates")
            }
            vertices.append(Vector(x: x, y: y, z: z))
        case "f":
            guard fields.count >= 4 else {
                throw InvalidOBJ(line: number, reason: "expected at least three vertex indices")
            }
            let face = try fields.dropFirst().map { token -> Vector in
                guard let index = Int(token), index > 0, index <= vertices.count else {
                    throw InvalidOBJ(line: number, reason: "invalid or missing vertex \(token)")
                }
                return vertices[index - 1]
            }

            let first = face[0]
            for index in 1 ..< face.count - 1 {
                let second = face[index]
                let third = face[index + 1]
                let firstEdge = second - first
                let secondEdge = third - first
                let normal = firstEdge.cross(secondEdge).unit
                    ?? second.direction(from: first).cross(third.direction(from: first)).unit
                guard let normal else {
                    throw InvalidOBJ(line: number, reason: "degenerate triangle")
                }
                stl += "  facet normal \(normal.stl)\n"
                stl += "    outer loop\n"
                stl += "      vertex \(first.stl)\n"
                stl += "      vertex \(second.stl)\n"
                stl += "      vertex \(third.stl)\n"
                stl += "    endloop\n  endfacet\n"
            }
        default:
            throw InvalidOBJ(line: number, reason: "expected a vertex, face or comment")
        }
    }
    return stl + "endsolid model\n"
}

do {
    let args = CommandLine.arguments
    guard args.count == 3 else {
        fputs("Usage: swift obj_to_stl.swift INPUT.obj OUTPUT.stl\n", stderr)
        exit(1)
    }
    let obj = try String(contentsOfFile: args[1], encoding: .utf8)
    let stl = try convert(obj)
    try stl.write(toFile: args[2], atomically: true, encoding: .utf8)
} catch {
    fputs("\(error)\n", stderr)
    exit(1)
}
