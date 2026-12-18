public struct HTMLRenderOptions: Sendable {
    public let recordsDiagnostics: Bool
    public let capturesClientHandlerClosures: Bool
    public let emitsBrowserHydrationMarkers: Bool
    public let componentEnvironmentOverrides: [String: EnvironmentValues]

    public let edgeDeployment: String?
    public let destination: RenderDestination
    public let resources: [ComponentResourceKey: PublishedContent]
    public let deployment: String
    public let publication: String?

    public init(
        recordsDiagnostics: Bool = true,
        capturesClientHandlerClosures: Bool = true,
        emitsBrowserHydrationMarkers: Bool = false,
        componentEnvironmentOverrides: [String: EnvironmentValues] = [:],
        edgeDeployment: String? = nil,
        destination: RenderDestination = .origin,
        resources: [ComponentResourceKey: PublishedContent] = [:],
        deployment: String = "",
        publication: String? = nil
    ) {
        self.edgeDeployment = edgeDeployment
        self.destination = destination
        self.resources = resources
        self.deployment = deployment
        self.publication = publication
        self.recordsDiagnostics = recordsDiagnostics
        self.capturesClientHandlerClosures = capturesClientHandlerClosures
        self.emitsBrowserHydrationMarkers = emitsBrowserHydrationMarkers
        self.componentEnvironmentOverrides = componentEnvironmentOverrides
    }

    public static let development = HTMLRenderOptions()

    public static let production = HTMLRenderOptions(
        recordsDiagnostics: false,
        capturesClientHandlerClosures: false,
        emitsBrowserHydrationMarkers: false
    )

    public func withResources(_ manifest: ComponentResources?, edgeDeployment: String? = nil) -> HTMLRenderOptions {
        guard let manifest else { return self }
        return HTMLRenderOptions(
            recordsDiagnostics: recordsDiagnostics, capturesClientHandlerClosures: capturesClientHandlerClosures,
            emitsBrowserHydrationMarkers: emitsBrowserHydrationMarkers,
            componentEnvironmentOverrides: componentEnvironmentOverrides, edgeDeployment: edgeDeployment, destination: destination,
            resources: manifest.entries, deployment: manifest.deployment, publication: manifest.publication
        )
    }

    public func withBrowserHydrationMarkers() -> HTMLRenderOptions {
        HTMLRenderOptions(
            recordsDiagnostics: recordsDiagnostics,
            capturesClientHandlerClosures: capturesClientHandlerClosures,
            emitsBrowserHydrationMarkers: true,
            componentEnvironmentOverrides: componentEnvironmentOverrides,
            edgeDeployment: edgeDeployment, destination: destination, resources: resources, deployment: deployment, publication: publication
        )
    }

    public func withClientHandlerClosures(_ capturesClientHandlerClosures: Bool) -> HTMLRenderOptions {
        HTMLRenderOptions(
            recordsDiagnostics: recordsDiagnostics,
            capturesClientHandlerClosures: capturesClientHandlerClosures,
            emitsBrowserHydrationMarkers: emitsBrowserHydrationMarkers,
            componentEnvironmentOverrides: componentEnvironmentOverrides,
            edgeDeployment: edgeDeployment, destination: destination, resources: resources, deployment: deployment, publication: publication
        )
    }

    public func withBrowserHydrationMarkers(_ emitsBrowserHydrationMarkers: Bool) -> HTMLRenderOptions {
        HTMLRenderOptions(
            recordsDiagnostics: recordsDiagnostics,
            capturesClientHandlerClosures: capturesClientHandlerClosures,
            emitsBrowserHydrationMarkers: emitsBrowserHydrationMarkers,
            componentEnvironmentOverrides: componentEnvironmentOverrides,
            edgeDeployment: edgeDeployment, destination: destination, resources: resources, deployment: deployment, publication: publication
        )
    }

    public func withComponentEnvironmentOverrides(
        _ componentEnvironmentOverrides: [String: EnvironmentValues]
    ) -> HTMLRenderOptions {
        HTMLRenderOptions(
            recordsDiagnostics: recordsDiagnostics,
            capturesClientHandlerClosures: capturesClientHandlerClosures,
            emitsBrowserHydrationMarkers: emitsBrowserHydrationMarkers,
            componentEnvironmentOverrides: componentEnvironmentOverrides,
            edgeDeployment: edgeDeployment, destination: destination, resources: resources, deployment: deployment, publication: publication
        )
    }
}
