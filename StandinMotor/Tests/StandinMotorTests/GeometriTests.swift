import Foundation
import Testing
@testable import StandinMotor

@Suite struct GeometriTests {
    @Test func tablo() throws {
        let t: [[Double]] = [[0, 0, 3000, 3000, 3000, 1875, 1125, 7.2], [5, 0, 3000, 3000, 3000, 1426.654, 1573.346, 5.0657],
                             [5, 2, 4200, 2600, 4263.159, 1528.658, 1073.202, 7.7635], [-3, -1.5, 3500, 7000, 3462.694, 3273.287, 3726.899, 4.1905]]
        for (i, r) in t.enumerated() {
            let k = Kamera(genislik: i == 3 ? 12000 : 6000, yukseklik: i == 3 ? 8000 : 4000, f: i == 3 ? 8200 : 4500, egim: r[0] * .pi / 180, yatma: r[1] * .pi / 180, yukseklikMetre: i == 3 ? 1.2 : 1.6)
            let a = try yerlestir(k, ayak: Nokta(r[2], r[3]), boyMetre: 1.8)
            for (v, z) in zip([a.tepe.x, a.tepe.y, a.boyPiksel, a.uzaklikMetre], r.dropFirst(4)) { #expect(abs(v - z) < 0.01) }
        }
    }
}
