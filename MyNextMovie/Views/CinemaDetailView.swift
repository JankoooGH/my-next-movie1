import MapKit
import SwiftUI

struct CinemaDetailView: View {
    @State private var viewModel: CinemaDetailViewModel
    @State private var lookAroundScene: MKLookAroundScene?

    init(cinema: Cinema, userLocation: UserLocation, findRoute: @escaping CinemaRouteFinder) {
        _viewModel = State(
            initialValue: CinemaDetailViewModel(
                cinema: cinema,
                userLocation: userLocation,
                findRoute: findRoute
            )
        )
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        List {
            mapSection
            addressSection
            routeSection(viewModel: viewModel)
            linksSection(viewModel: viewModel)
            lookAroundSection
        }
        .listStyle(.insetGrouped)
        .navigationTitle(viewModel.cinema.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: viewModel.travelMode) {
            await viewModel.loadRoute()
        }
        .task {
            lookAroundScene = await findLookAroundScene(viewModel.cinema)
        }
    }

    private var mapSection: some View {
        Section {
            Map(
                initialPosition: .region(
                    MKCoordinateRegion(
                        center: cinemaCoordinate(viewModel.cinema),
                        latitudinalMeters: 1_500,
                        longitudinalMeters: 1_500
                    )
                )
            ) {
                Marker(viewModel.cinema.name, coordinate: cinemaCoordinate(viewModel.cinema))
                if viewModel.routeState == .loaded {
                    MapPolyline(viewModel.route.line)
                        .stroke(.blue, lineWidth: 5)
                }
            }
            .frame(height: 230)
            .clipShape(RoundedRectangle(cornerRadius: posterCornerRadius))
            .listRowInsets(EdgeInsets())
        }
    }

    private var addressSection: some View {
        Section("Address") {
            Label(viewModel.cinema.address, systemImage: symbolNameCinema)
            if viewModel.userLocation.isKnown {
                let distance = distanceInMeters(
                    from: userCoordinate(viewModel.userLocation),
                    to: cinemaCoordinate(viewModel.cinema)
                )
                Label(formattedDistance(distance), systemImage: symbolNameWalking)
            } else {
                Label("Distance unavailable", systemImage: symbolNameLocationOff)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func routeSection(viewModel: Bindable<CinemaDetailViewModel>) -> some View {
        Section("Way There") {
            Picker("Travel mode", selection: viewModel.travelMode) {
                Label("Walk", systemImage: symbolNameWalking)
                    .tag(TravelMode.walking)
                Label("Drive", systemImage: symbolNameDriving)
                    .tag(TravelMode.driving)
            }
            .pickerStyle(.segmented)
            .disabled(!viewModel.wrappedValue.canFindRoute)

            switch viewModel.wrappedValue.routeState {
            case .idle:
                if !viewModel.wrappedValue.canFindRoute {
                    Text("Turn on location to find a route.")
                        .foregroundStyle(.secondary)
                }
            case .loading:
                ProgressView("Finding route")
            case .loaded:
                Text(viewModel.wrappedValue.routeSummary(viewModel.wrappedValue.route))
            case .failed:
                Text(viewModel.wrappedValue.errorMessage)
                    .foregroundStyle(.red)
            }
        }
    }

    private func linksSection(viewModel: Bindable<CinemaDetailViewModel>) -> some View {
        Section {
            Button {
                openCinemaInMaps(viewModel.wrappedValue.cinema, travelMode: viewModel.wrappedValue.travelMode)
            } label: {
                Label("Directions in Maps", systemImage: symbolNameDirections)
            }

            if let url = phoneURL(viewModel.wrappedValue.cinema) {
                Link(destination: url) {
                    Label("Call cinema", systemImage: symbolNamePhone)
                }
            }

            if let url = websiteURL(viewModel.wrappedValue.cinema) {
                Link(destination: url) {
                    Label("Cinema website", systemImage: symbolNameWebsite)
                }
            }
        }
    }

    @ViewBuilder
    private var lookAroundSection: some View {
        Section("Look Around") {
            if let lookAroundScene {
                LookAroundPreview(initialScene: lookAroundScene)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: posterCornerRadius))
            } else {
                Text("Look Around imagery is unavailable.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
