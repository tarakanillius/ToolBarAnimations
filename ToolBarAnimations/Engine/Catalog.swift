/// Every animation in the app, in the order the panel shows them.
/// To add one, write a `ToolbarScene` and list it here.
@MainActor
enum Catalog {
    static let all: [SceneKind] = [
        SceneKind(GardenScene.self),
        SceneKind(LeavesScene.self),
        SceneKind(FirefliesScene.self),
        SceneKind(SnowScene.self),
        SceneKind(RainScene.self),
        SceneKind(OceanScene.self),
        SceneKind(AquariumScene.self),
        SceneKind(AuroraScene.self),
        SceneKind(SpaceScene.self),
        SceneKind(FireworksScene.self),
        SceneKind(FireScene.self),
        SceneKind(LavaScene.self),
        SceneKind(MatrixScene.self),
        SceneKind(CityScene.self),
        SceneKind(TrainScene.self),
        SceneKind(CatScene.self),
        SceneKind(SoundScene.self),
    ]

    static func kind(_ id: String) -> SceneKind { all.first { $0.id == id } ?? all[0] }
}
