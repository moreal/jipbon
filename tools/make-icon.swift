#!/usr/bin/env swift
// Jipbon 아이콘을 CoreGraphics로 그리고 PNG로 쓴다.
// 사용법: swift tools/make-icon.swift <out.png> <size>
// site/icon.svg와 같은 기하를 0..100 좌표계(오른쪽 +x, 아래 +y)로 쓴다.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
	FileHandle.standardError.write(Data("make-icon: \(message)\n".utf8))
	exit(1)
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
	fail("usage: swift tools/make-icon.swift <out.png> <size>")
}
guard let size = Int(arguments[2]), size > 0 else {
	fail("size must be a positive integer, got '\(arguments[2])'")
}
let outputURL = URL(fileURLWithPath: arguments[1])

guard let space = CGColorSpace(name: CGColorSpace.sRGB),
	let context = CGContext(
		data: nil,
		width: size,
		height: size,
		bitsPerComponent: 8,
		bytesPerRow: 0,
		space: space,
		bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
	)
else {
	fail("could not create a \(size)x\(size) bitmap context")
}

func color(_ red: UInt8, _ green: UInt8, _ blue: UInt8) -> CGColor {
	CGColor(
		srgbRed: CGFloat(red) / 255,
		green: CGFloat(green) / 255,
		blue: CGFloat(blue) / 255,
		alpha: 1
	)
}

let background = color(0x15, 0x1E, 0x28)
let lines = color(0xF4, 0xF7, 0xFA)
let accent = color(0x59, 0xB0, 0xE8)

// 0..100 좌표계를 y 아래로 쓰기 위해 뒤집는다.
let scale = CGFloat(size) / 100
context.translateBy(x: 0, y: CGFloat(size))
context.scaleBy(x: scale, y: -scale)
context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)

let canvas = CGRect(x: 0, y: 0, width: 100, height: 100)
context.setFillColor(background)
context.addPath(CGPath(roundedRect: canvas, cornerWidth: 22.5, cornerHeight: 22.5, transform: nil))
context.fillPath()

// 평면도 윤곽과 두 방을 가르는 벽. 가운데 벽은 문 자리에서 끊긴다.
context.setStrokeColor(lines)
context.setLineWidth(5)
context.setLineCap(.round)
context.setLineJoin(.round)
context.beginPath()
context.move(to: CGPoint(x: 20, y: 22))
context.addLine(to: CGPoint(x: 80, y: 22))
context.addLine(to: CGPoint(x: 80, y: 78))
context.addLine(to: CGPoint(x: 20, y: 78))
context.closePath()
context.move(to: CGPoint(x: 50, y: 22))
context.addLine(to: CGPoint(x: 50, y: 42))
context.move(to: CGPoint(x: 50, y: 64))
context.addLine(to: CGPoint(x: 50, y: 78))
context.strokePath()

// 문짝과 4분원 스윙. 반지름 22, 중심 (50, 42).
context.setStrokeColor(accent)
context.setLineWidth(3)
context.beginPath()
context.move(to: CGPoint(x: 50, y: 42))
context.addLine(to: CGPoint(x: 28, y: 42))
context.move(to: CGPoint(x: 28, y: 42))
context.addCurve(
	to: CGPoint(x: 50, y: 64),
	control1: CGPoint(x: 28, y: 54.15),
	control2: CGPoint(x: 37.85, y: 64)
)
context.strokePath()

guard let image = context.makeImage() else {
	fail("could not read the rendered image")
}
guard let destination = CGImageDestinationCreateWithURL(
	outputURL as CFURL,
	UTType.png.identifier as CFString,
	1,
	nil
) else {
	fail("could not open \(outputURL.path) for writing")
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else {
	fail("could not write \(outputURL.path)")
}

print("wrote \(outputURL.path) at \(size)x\(size)")
