import MapKit
import SwiftUI

enum CinemaMapPlacement: Equatable {
    case tab
    case sheet
}

struct CinemaMapView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: CinemaMapViewModel

    let findRoute: CinemaRouteFinder
    let placement: CinemaMapPlacement

    @State private var cameraPosition: MapCameraPosition = .region(wroclawMapRegion)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                map
                    .containerRelativeFrame(.vertical) { height, _ in height * 0.45 }
                if viewModel.isLocationUnavailable {
                    Label(
                        "Turn on location to see distances and routes.",
                        systemImage: symbolNameLocationOff
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.vertical, spacingSmall)
                }
                cinemaList
            }
            .navigationTitle("Cinemas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if placement == .sheet {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .navigationDestination(for: Cinema.self) { cinema in
                CinemaDetailView(
                    cinema: cinema,
                    userLocation: viewModel.userLocation,
                    findRoute: findRoute
                )
            }
            .onChange(of: viewModel.selectedCinemaId) { _, cinemaId in
                guard cinemaId != noCinemaSelected else {
                    return
                }
                let position = positionOfCinema(viewModel.cinemas, cinemaId: cinemaId)
                guard position != cinemaNotFound else {
                    return
                }
                let cinema = viewModel.cinemas[position]
                cameraPosition = .region(
                    regionMoved(viewModel.visibleRegion, to: cinemaCoordinate(cinema))
                )
            }
            .task {
                await viewModel.locateUserIfNeeded()
            }
        }
    }

    private var map: some View {
        Map(position: $cameraPosition, selection: mapSelection) {
            UserAnnotation()
            ForEach(viewModel.cinemas) { cinema in
                Marker(
                    cinema.name,
                    systemImage: symbolNameCinema,
                    coordinate: cinemaCoordinate(cinema)
                )
                .tag(cinema.id)
            }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .onMapCameraChange { context in
            viewModel.visibleRegion = context.region
        }
        .overlay(alignment: .topTrailing) {
            if viewModel.isLocating {
                ProgressView()
                    .padding(spacingMedium)
            }
        }
    }

    private var mapSelection: Binding<String?> {
        Binding(
            get: {
                viewModel.selectedCinemaId == noCinemaSelected
                    ? nil
                    : viewModel.selectedCinemaId
            },
            set: { viewModel.selectCinema($0) }
        )
    }

    private var cinemaList: some View {
        ScrollViewReader { proxy in
            List(viewModel.cinemas) { cinema in
                HStack(spacing: spacingSmall) {
                    Button {
                        viewModel.toggleCinema(cinema)
                    } label: {
                        VStack(alignment: .leading, spacing: spacingExtraSmall) {
                            Text(cinema.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(cinema.address)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            let distance = formattedDistance(cinema.distanceInMeters)
                            if !distance.isEmpty {
                                Label(distance, systemImage: symbolNameWalking)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: cinema) {
                        Image(systemName: symbolNameDetails)
                            .font(.title3)
                    }
                    .accessibilityLabel("Details for \(cinema.name)")
                }
                .padding(.vertical, spacingExtraSmall)
                .listRowBackground(
                    viewModel.selectedCinemaId == cinema.id ? Color.accentColor.opacity(0.12) : nil
                )
                .id(cinema.id)
            }
            .listStyle(.plain)
            .onChange(of: viewModel.selectedCinemaId) { _, cinemaId in
                guard cinemaId != noCinemaSelected else {
                    return
                }
                withAnimation {
                    proxy.scrollTo(cinemaId, anchor: .center)
                }
            }
        }
    }
}
