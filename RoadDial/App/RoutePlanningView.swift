import MapKit
import SwiftUI

struct RoutePlanningView: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var planner: RoutePlanner
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var query = ""
    @State private var lastTick = Date()
    @FocusState private var editing: Bool

    var body: some View {
        let now = max(lastTick, Date())
        let point = model.currentPoint(at: now)
        let moving = model.feed.source != .demo && isMoving(at: now)
        return NavigationStack {
                Form {
                    if model.feed.source == .demo {
                        Section {
                            Label("Demo route", systemImage: "play.circle")
                            Text("Shanghai city centre")
                            Button("Use iPhone GPS to plan a route") { model.choose(.gps) }
                        }
                    } else if moving {
                        Section { Label("Plan your route while parked", systemImage: "parkingsign.circle") }
                    } else {
                        if point == nil {
                            Section {
                                Label(LocalizedStringKey(model.message ?? "Waiting for a fresh location"),
                                      systemImage: "location.slash")
                                if model.message == "Location access unavailable" {
                                    Button("Open location settings") {
                                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                                    }
                                }
                            }
                        }
                        Section {
                            TextField("Place or address", text: $query)
                                .focused($editing).submitLabel(.search)
                                .onSubmit { find() }
                            Button("Search Apple Maps") { find() }
                                .disabled(point == nil || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || planner.offline)
                        } header: { Text("Destination") } footer: {
                            Text("Plan while parked. Apple Maps uses your search and current location to calculate a driving route.")
                        }
                        if planner.phase == .results {
                            Section("Search results") {
                                ForEach(planner.results, id: \.self) { item in
                                    Button {
                                        guard let origin = model.currentPoint(at: Date()), !isMoving(at: Date()) else { return }
                                        editing = false
                                        Task { await planner.calculate(to: item, from: origin) }
                                    } label: {
                                        VStack(alignment: .leading) {
                                            Text(verbatim: item.name ?? String(localized: "Destination"))
                                            if let detail = address(item) { Text(verbatim: detail).font(.caption).foregroundStyle(.secondary) }
                                        }
                                    }
                                }
                            }
                        }
                        if let message = phaseText {
                            Section {
                                HStack {
                                    if planner.phase == .searching || planner.phase == .calculating { ProgressView() }
                                    Text(LocalizedStringKey(message))
                                }
                            }
                        }
                        if let route = planner.route {
                            Section("Planned route") {
                                Text(verbatim: route.title)
                                Button("Clear route") { planner.clearRoute() }
                            }
                        }
                    }
                }
                .onChange(of: moving) { _, isMoving in
                    if isMoving { editing = false; planner.cancelRequests() }
                }
            .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { lastTick = $0 }
            .onChange(of: query) { _, _ in planner.cancelRequests() }
            .onChange(of: planner.phase) { _, phase in if phase == .ready { dismiss() } }
            .onDisappear { planner.cancelRequests() }
            .navigationTitle("iPhone route")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func address(_ item: MKMapItem) -> String? {
        if #available(iOS 26.0, *) { return item.address?.fullAddress }
        return item.placemark.title
    }

    private var phaseText: String? {
        switch planner.phase {
        case .offline: return "Offline. Connect to search or calculate a route."
        case .searching: return "Searching Apple Maps…"
        case .calculating: return "Calculating driving route…"
        case .empty: return "No places found. Try another search."
        case .failed: return "Map service unavailable. Try again."
        case .noRoute: return "No driving route found."
        default: return nil
        }
    }

    private func isMoving(at now: Date) -> Bool {
        for reading in [model.feed.reading(at: now), model.reading(at: now)] {
            if case .live(let speed) = reading, speed >= 1.5 { return true }
        }
        return false
    }

    private func find() {
        let now = Date()
        guard model.feed.source != .demo, !isMoving(at: now), let origin = model.currentPoint(at: now) else { return }
        editing = false
        Task { await planner.find(query, near: origin) }
    }
}
