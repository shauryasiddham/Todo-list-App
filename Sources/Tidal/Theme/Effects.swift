import AppKit
import SwiftUI

enum Feedback {
    static func completed() {
        if let name = Prefs.sound.systemName, let sound = NSSound(named: NSSound.Name(name)) {
            sound.stop()
            sound.play()
        }
        if Prefs.hapticsEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    static func preview(_ sound: CompletionSound) {
        if let name = sound.systemName { NSSound(named: NSSound.Name(name))?.play() }
    }
}

/// A small burst of particles from a checkbox.
struct ConfettiBurst: View {
    let colors: [Color]
    var count = 14
    var spread: CGFloat = 34

    @State private var fired = false

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                let angle = Double(i) / Double(count) * 2 * .pi + Double(i % 3) * 0.2
                let distance = spread * (0.7 + 0.3 * CGFloat((i * 7) % 5) / 4)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(colors[i % colors.count])
                    .frame(width: i.isMultiple(of: 2) ? 5 : 3, height: i.isMultiple(of: 2) ? 3 : 6)
                    .rotationEffect(.degrees(fired ? Double(i * 47) : 0))
                    .offset(x: fired ? CGFloat(cos(angle)) * distance : 0,
                            y: fired ? CGFloat(sin(angle)) * distance + 8 : 0)
                    .opacity(fired ? 0 : 1)
                    .scaleEffect(fired ? 0.6 : 1)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 0.75)) { fired = true }
        }
    }
}

/// An expanding ring.
struct RippleBurst: View {
    let color: Color
    @State private var fired = false

    var body: some View {
        Circle()
            .strokeBorder(color, lineWidth: fired ? 0.5 : 3)
            .frame(width: 20, height: 20)
            .scaleEffect(fired ? 2.6 : 0.8)
            .opacity(fired ? 0 : 0.9)
            .allowsHitTesting(false)
            .onAppear { withAnimation(.easeOut(duration: 0.6)) { fired = true } }
    }
}

/// Full-window celebration when the daily goal is reached.
struct GoalCelebration: View {
    let accent: Color
    let onFinish: () -> Void

    @State private var start = Date.now

    private struct Piece {
        let x: Double, speed: Double, drift: Double, size: Double, spin: Double, hue: Int
    }

    private let pieces: [Piece] = (0..<90).map { i in
        Piece(x: Double((i * 37) % 100) / 100,
              speed: 0.55 + Double((i * 13) % 40) / 100,
              drift: Double((i * 29) % 21 - 10) / 100,
              size: 5 + Double(i % 5),
              spin: Double((i * 53) % 360),
              hue: i % 6)
    }

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start)
            Canvas { gc, size in
                let palette: [Color] = [accent, .pink, .yellow, .mint, .orange, .purple]
                for p in pieces {
                    let y = -20 + t * p.speed * size.height
                    guard y < size.height + 20 else { continue }
                    let x = p.x * size.width + sin(t * 3 + p.spin) * 18 + p.drift * t * 200
                    var piece = gc
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .degrees(p.spin + t * 220))
                    piece.opacity = max(0, 1 - t / 2.6)
                    piece.fill(Path(CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.size / 2)),
                               with: .color(palette[p.hue]))
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .task {
            try? await Task.sleep(for: .seconds(2.8))
            onFinish()
        }
    }
}
