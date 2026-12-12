// Run with swift Tools/Artwork.swift from the repository root.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let tau = Double.pi * 2
func color(_ r: Double, _ g: Double, _ b: Double, _ alpha: Double = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, alpha])!
}
func paint(icon: Bool) {
    let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: (icon ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast).rawValue)!
    context.translateBy(x: 512, y: 512)
    if icon {
        context.setFillColor(color(0.021,0.046,0.13))
        context.fill(CGRect(x:-512,y:-512,width:1024,height:1024))
        context.scaleBy(x: 0.84, y: 0.84)
    }
    let disk = CGRect(x:-473,y:-473,width:946,height:946)
    let colors = [color(0.46,0.93,1),color(0.23,0.45,1),color(0.21,0.12,0.73),
                  color(0.031,0.045,0.25),color(0.008,0.014,0.088)]
    context.addEllipse(in: disk)
    context.clip()
    let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0,0.23,0.49,0.77,1])!
    context.drawRadialGradient(gradient, startCenter: CGPoint(x:-210,y:420), startRadius: 0,
        endCenter: CGPoint(x:-210,y:420), endRadius: 890, options: .drawsAfterEndLocation)
    context.setBlendMode(.plusLighter)
    // Swept, twisting bundles of thin filaments. Each stripe follows the sphere.
    func ribbon(_ angle: Double, _ phase: Double, _ tint: [Double], _ amount: Double) {
        context.saveGState()
        context.rotate(by: angle)
        for i in 0...200 {
            let u = Double(i) / 200
            let path = CGMutablePath()
            for j in 0...300 {
                let v = Double(j) / 300, t = v * Double.pi
                let x = -480*cos(t)
                let amplitude = (0.56+0.36*cos(phase+u*4.0))
                let y = 475*sin(t) * (amplitude*sin(2.1*t + phase + 1.5*u) + 0.9*(u-0.5))
                let p = CGPoint(x:x,y:y)
                if j == 0 { path.move(to:p) } else { path.addLine(to:p) }
            }
            let a = amount * (0.033+0.19*pow(u,4)+0.13*pow(1-u,8))
            context.addPath(path)
            context.setStrokeColor(color(tint[0],tint[1],tint[2],a))
            context.setLineWidth(i % 5 == 0 ? 2.9 : 1.3)
            context.strokePath()
        }
        context.restoreGState()
    }
    ribbon(-0.45, 1.0, [0.22,0.91,1],1.55)
    ribbon(0.27,2.0,[0.23,0.61,1],1.45)
    ribbon(0.75,4.24,[0.70,0.28,1],1.75)
    ribbon(-0.25,3.4,[0.23,0.92,1],1.03)
    let rim = CGGradient(colorsSpace: space, colors: [color(0,0,0,0),color(0.2,0.36,0.95,0.28),color(0.65,0.92,1,0.82)] as CFArray, locations: [0,0.82,1])!
    context.drawRadialGradient(rim,startCenter:.zero,startRadius:350,endCenter:.zero,endRadius:473,options:[])
    let file = icon ? "AppIcon.appiconset/Icon.png" : "Iris.imageset/Iris.png"
    let url = URL(fileURLWithPath: "App/Assets.xcassets/" + file)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest,context.makeImage()!,nil)
    precondition(CGImageDestinationFinalize(dest))
}
paint(icon: true)
paint(icon: false)
