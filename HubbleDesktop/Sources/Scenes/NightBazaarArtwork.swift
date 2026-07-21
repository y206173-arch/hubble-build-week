import SwiftUI

enum NightBazaarStop: String, CaseIterable, Identifiable {
    case betaLab = "Beta Lab"
    case teaHouse = "Lantern Tea"
    case pixelPattern = "Pixel & Pattern"
    case meetingSquare = "Meeting Square"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .betaLab: return "shippingbox.fill"
        case .teaHouse: return "cup.and.saucer.fill"
        case .pixelPattern: return "paintbrush.pointed.fill"
        case .meetingSquare: return "person.2.fill"
        }
    }

    var buttonPoint: CGPoint {
        switch self {
        case .betaLab: return CGPoint(x: 0.24, y: 0.34)
        case .teaHouse: return CGPoint(x: 0.53, y: 0.30)
        case .pixelPattern: return CGPoint(x: 0.78, y: 0.40)
        case .meetingSquare: return CGPoint(x: 0.51, y: 0.60)
        }
    }

    var kebiPoint: CGPoint {
        switch self {
        case .betaLab: return CGPoint(x: 0.27, y: 0.62)
        case .teaHouse: return CGPoint(x: 0.52, y: 0.55)
        case .pixelPattern: return CGPoint(x: 0.74, y: 0.61)
        case .meetingSquare: return CGPoint(x: 0.51, y: 0.72)
        }
    }
}

struct NightBazaarArtwork: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x06101F), Color(hex: 0x0D1B2B), Color(hex: 0x17212A)],
                startPoint: .top,
                endPoint: .bottom
            )

            Canvas(opaque: false, rendersAsynchronously: true) { context, size in
                drawStars(in: &context, size: size)
                drawSkyline(in: &context, size: size)
                drawGround(in: &context, size: size)
                drawStorefronts(in: &context, size: size)
                drawStreetDetails(in: &context, size: size)
            }
        }
        .accessibilityHidden(true)
    }

    private func drawStars(in context: inout GraphicsContext, size: CGSize) {
        let stars: [CGPoint] = [
            .init(x: 0.06, y: 0.10), .init(x: 0.12, y: 0.19), .init(x: 0.18, y: 0.08),
            .init(x: 0.27, y: 0.16), .init(x: 0.34, y: 0.07), .init(x: 0.42, y: 0.12),
            .init(x: 0.51, y: 0.06), .init(x: 0.57, y: 0.18), .init(x: 0.66, y: 0.09),
            .init(x: 0.74, y: 0.16), .init(x: 0.83, y: 0.07), .init(x: 0.91, y: 0.15),
            .init(x: 0.96, y: 0.05), .init(x: 0.39, y: 0.22), .init(x: 0.69, y: 0.23)
        ]

        for (index, point) in stars.enumerated() {
            let diameter: CGFloat = index.isMultiple(of: 4) ? 2.4 : 1.3
            let rect = CGRect(
                x: point.x * size.width,
                y: point.y * size.height,
                width: diameter,
                height: diameter
            )
            context.fill(
                Circle().path(in: rect),
                with: .color(index.isMultiple(of: 3) ? HubbleTheme.warm.opacity(0.9) : .white.opacity(0.62))
            )
        }
    }

    private func drawSkyline(in context: inout GraphicsContext, size: CGSize) {
        let widths: [CGFloat] = [0.08, 0.07, 0.10, 0.075, 0.095, 0.065, 0.11, 0.08, 0.09, 0.07, 0.10]
        let heights: [CGFloat] = [0.14, 0.20, 0.12, 0.23, 0.16, 0.19, 0.13, 0.25, 0.18, 0.21, 0.15]
        var x: CGFloat = -0.02

        for index in widths.indices {
            let width = widths[index] * size.width
            let height = heights[index] * size.height
            let rect = CGRect(x: x * size.width, y: size.height * 0.36 - height, width: width, height: height)
            context.fill(
                RoundedRectangle(cornerRadius: 3).path(in: rect),
                with: .color(Color(hex: index.isMultiple(of: 2) ? 0x101C29 : 0x0B1724))
            )

            let columns = max(2, Int(width / 22))
            let rows = max(2, Int(height / 25))
            for row in 0..<rows {
                for column in 0..<columns where (row + column + index).isMultiple(of: 3) {
                    let window = CGRect(
                        x: rect.minX + 9 + CGFloat(column) * 18,
                        y: rect.minY + 10 + CGFloat(row) * 21,
                        width: 5,
                        height: 7
                    )
                    context.fill(Rectangle().path(in: window), with: .color(HubbleTheme.warm.opacity(0.68)))
                }
            }
            x += widths[index] - 0.004
        }
    }

    private func drawGround(in context: inout GraphicsContext, size: CGSize) {
        var ground = Path()
        ground.move(to: CGPoint(x: 0, y: size.height * 0.45))
        ground.addLine(to: CGPoint(x: size.width, y: size.height * 0.45))
        ground.addLine(to: CGPoint(x: size.width, y: size.height))
        ground.addLine(to: CGPoint(x: 0, y: size.height))
        ground.closeSubpath()
        context.fill(ground, with: .color(Color(hex: 0x1A242B)))

        let vanishingPoint = CGPoint(x: size.width * 0.52, y: size.height * 0.43)
        for fraction in stride(from: 0.0, through: 1.0, by: 0.08) {
            var line = Path()
            line.move(to: vanishingPoint)
            line.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
            context.stroke(line, with: .color(Color.white.opacity(0.035)), lineWidth: 1)
        }

        for y in stride(from: size.height * 0.49, through: size.height, by: 30) {
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(line, with: .color(Color.white.opacity(0.045)), lineWidth: 1)
        }

        var route = Path()
        route.move(to: CGPoint(x: size.width * 0.17, y: size.height * 0.82))
        route.addLine(to: CGPoint(x: size.width * 0.31, y: size.height * 0.66))
        route.addLine(to: CGPoint(x: size.width * 0.50, y: size.height * 0.73))
        route.addLine(to: CGPoint(x: size.width * 0.72, y: size.height * 0.62))
        route.addLine(to: CGPoint(x: size.width * 0.84, y: size.height * 0.79))
        context.stroke(
            route,
            with: .color(HubbleTheme.cobalt.opacity(0.52)),
            style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [8, 10])
        )
    }

    private func drawStorefronts(in context: inout GraphicsContext, size: CGSize) {
        drawStorefront(
            in: &context,
            rect: CGRect(x: size.width * 0.10, y: size.height * 0.30, width: size.width * 0.27, height: size.height * 0.28),
            wall: Color(hex: 0x27374B),
            awning: HubbleTheme.cobalt,
            size: size
        )
        drawStorefront(
            in: &context,
            rect: CGRect(x: size.width * 0.40, y: size.height * 0.25, width: size.width * 0.24, height: size.height * 0.26),
            wall: Color(hex: 0x5B3B2E),
            awning: HubbleTheme.warm,
            size: size
        )
        drawStorefront(
            in: &context,
            rect: CGRect(x: size.width * 0.68, y: size.height * 0.34, width: size.width * 0.26, height: size.height * 0.25),
            wall: Color(hex: 0x22313D),
            awning: Color(hex: 0x8B5F9B),
            size: size
        )
    }

    private func drawStorefront(
        in context: inout GraphicsContext,
        rect: CGRect,
        wall: Color,
        awning: Color,
        size: CGSize
    ) {
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.34), radius: 12, x: 0, y: 8))
            layer.fill(RoundedRectangle(cornerRadius: 8).path(in: rect), with: .color(wall))
        }

        let roof = CGRect(x: rect.minX - 5, y: rect.minY - 11, width: rect.width + 10, height: 22)
        context.fill(RoundedRectangle(cornerRadius: 5).path(in: roof), with: .color(Color(hex: 0x111B24)))

        let sign = CGRect(x: rect.minX + rect.width * 0.15, y: rect.minY + 18, width: rect.width * 0.70, height: 34)
        context.fill(RoundedRectangle(cornerRadius: 6).path(in: sign), with: .color(Color(hex: 0x101B27)))
        context.stroke(RoundedRectangle(cornerRadius: 6).path(in: sign), with: .color(awning.opacity(0.8)), lineWidth: 1.5)

        let window = CGRect(x: rect.minX + rect.width * 0.16, y: rect.minY + rect.height * 0.50, width: rect.width * 0.68, height: rect.height * 0.38)
        context.fill(RoundedRectangle(cornerRadius: 5).path(in: window), with: .color(HubbleTheme.warm.opacity(0.62)))
        context.stroke(RoundedRectangle(cornerRadius: 5).path(in: window), with: .color(Color.white.opacity(0.18)), lineWidth: 1)

        let awningRect = CGRect(x: window.minX - 5, y: window.minY - 10, width: window.width + 10, height: 18)
        let stripeWidth = awningRect.width / 7
        for stripe in 0..<7 {
            let stripeRect = CGRect(
                x: awningRect.minX + CGFloat(stripe) * stripeWidth,
                y: awningRect.minY,
                width: stripeWidth + 0.5,
                height: awningRect.height
            )
            context.fill(
                Rectangle().path(in: stripeRect),
                with: .color(stripe.isMultiple(of: 2) ? awning : Color(hex: 0xE9D7B9))
            )
        }

        let door = CGRect(x: rect.maxX - rect.width * 0.22, y: rect.maxY - rect.height * 0.32, width: rect.width * 0.14, height: rect.height * 0.32)
        context.fill(RoundedRectangle(cornerRadius: 3).path(in: door), with: .color(Color(hex: 0x0B151F)))
        let knob = CGRect(x: door.maxX - 8, y: door.midY, width: 3.5, height: 3.5)
        context.fill(Circle().path(in: knob), with: .color(HubbleTheme.warm))

        let glow = CGRect(x: rect.minX - 8, y: rect.maxY - 5, width: rect.width + 16, height: 12)
        context.fill(Ellipse().path(in: glow), with: .color(awning.opacity(0.09)))
    }

    private func drawStreetDetails(in context: inout GraphicsContext, size: CGSize) {
        let lampPoints: [CGPoint] = [
            CGPoint(x: 0.08, y: 0.65), CGPoint(x: 0.38, y: 0.57),
            CGPoint(x: 0.66, y: 0.66), CGPoint(x: 0.91, y: 0.72)
        ]

        for point in lampPoints {
            let x = point.x * size.width
            let y = point.y * size.height
            let post = CGRect(x: x - 2, y: y, width: 4, height: 57)
            context.fill(RoundedRectangle(cornerRadius: 2).path(in: post), with: .color(Color(hex: 0x101820)))
            let lantern = CGRect(x: x - 10, y: y - 12, width: 20, height: 25)
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: HubbleTheme.warm.opacity(0.55), radius: 10))
                layer.fill(RoundedRectangle(cornerRadius: 4).path(in: lantern), with: .color(HubbleTheme.warm.opacity(0.92)))
            }
            context.stroke(RoundedRectangle(cornerRadius: 4).path(in: lantern), with: .color(Color(hex: 0x202830)), lineWidth: 3)
        }

        let planterPoints: [CGPoint] = [
            CGPoint(x: 0.14, y: 0.74), CGPoint(x: 0.35, y: 0.83),
            CGPoint(x: 0.72, y: 0.82), CGPoint(x: 0.87, y: 0.63)
        ]
        for point in planterPoints {
            let rect = CGRect(x: point.x * size.width - 18, y: point.y * size.height - 7, width: 36, height: 17)
            context.fill(RoundedRectangle(cornerRadius: 4).path(in: rect), with: .color(Color(hex: 0x493529)))
            for offset in [-10.0, 0.0, 10.0] {
                let leaf = CGRect(x: rect.midX + offset - 7, y: rect.minY - 13, width: 14, height: 18)
                context.fill(Ellipse().path(in: leaf), with: .color(Color(hex: 0x426B45)))
            }
        }
    }
}
