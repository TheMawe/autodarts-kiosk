// KWin-Skript "autodarts-kiosk": hält den Chromium-Kiosk wirklich im Vollbild.
// Hintergrund: Öffnet sich die Bildschirmtastatur (Maliit), verkleinert KWin das aktive Fenster.
// Nach dem Schließen wächst Chromium nicht zurück, unten scheint die Taskleiste durch.
// Das Skript stellt das Vollbild wieder her, sobald keine Tastatur mehr offen ist.

function isKiosk(w) {
    return w && !w.deleted && w.resourceClass === "chromium" && w.fullScreen;
}

function keyboardOpen() {
    return workspace.stackingOrder.some(function (w) { return w.inputMethod && !w.deleted; });
}

function restore() {
    if (keyboardOpen()) return;
    workspace.stackingOrder.forEach(function (w) {
        if (!isKiosk(w) || !w.output) return;
        var out = w.output.geometry, g = w.frameGeometry;
        if (Math.abs(g.height - out.height) > 1 || Math.abs(g.width - out.width) > 1) {
            w.fullScreen = false;
            w.fullScreen = true;
        }
    });
}

var timer = new QTimer();
timer.singleShot = true;
timer.interval = 400;
timer.timeout.connect(restore);
function later() { timer.start(); }

workspace.windowRemoved.connect(function (w) { if (w && w.inputMethod) later(); });
workspace.windowAdded.connect(function (w) {
    if (!w) return;
    if (w.inputMethod) w.closed.connect(later);
    if (w.resourceClass === "chromium") w.frameGeometryChanged.connect(later);
});
workspace.stackingOrder.forEach(function (w) {
    if (w.resourceClass === "chromium") w.frameGeometryChanged.connect(later);
});
later();
