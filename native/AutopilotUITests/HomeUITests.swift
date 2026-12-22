import XCTest

/// Pruebas de interfaz en el simulador: arrancan Inicio con datos de muestra (`-previewHome`, sin
/// cuenta ni red) y comprueban lo que un usuario ve y toca.
final class HomeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-previewHome"]
        app.launch()
    }

    /// Etiqueta accesible de un día de esta semana: «jueves 24» (el día de hoy añade «, hoy» y los
    /// entrenados «, entrenaste», por eso se compara con `BEGINSWITH`).
    private func pill(_ weekIndex: Int) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date()
        let today = (calendar.component(.weekday, from: now) + 5) % 7 // lunes = 0
        let date = calendar.date(byAdding: .day, value: weekIndex - today, to: now) ?? now
        let names = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]
        return "\(names[weekIndex]) \(calendar.component(.day, from: date))"
    }

    private func button(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func expectSelected(_ element: XCUIElement, timeout: TimeInterval = 5) {
        expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    /// Hoy pinta su cabecera y la tarjeta de la sesión con sus acciones.
    func testHoyMuestraLaTarjetaDeLaSesion() {
        XCTAssertTrue(app.staticTexts["Hoy"].firstMatch.waitForExistence(timeout: 10))
        // Los botones de la tarjeta llevan el nombre de la sesión en su etiqueta («Empezar Full Body B»).
        XCTAssertTrue(button("Empezar").waitForExistence(timeout: 10) || button("Ver sesión").exists)
    }

    /// Deslizar la tarjeta a la izquierda avanza un día y mueve la tira de la semana.
    func testDeslizarLaTarjetaCambiaDeDia() {
        // Desde el jueves (siempre existe en la semana visible) se desliza al viernes.
        let thursday = button(pill(3))
        XCTAssertTrue(thursday.waitForExistence(timeout: 10))
        thursday.tap()
        expectSelected(thursday)
        // La píldora se marca al instante, pero el carrusel sigue encajando: deslizar antes se pierde.
        Thread.sleep(forTimeInterval: 0.8)

        app.swipeLeft()
        let friday = button(pill(4))
        XCTAssertTrue(friday.waitForExistence(timeout: 5))
        expectSelected(friday)
    }

    /// Tocar un día de la tira lleva el carrusel a ese día.
    func testTocarUnDiaDeLaTiraCambiaLaTarjeta() {
        let monday = button(pill(0))
        XCTAssertTrue(monday.waitForExistence(timeout: 10))
        monday.tap()
        expectSelected(monday)
    }
}
