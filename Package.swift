// swift-tools-version:5.5

import PackageDescription

let package = Package(name: "HibiraPush",
                      platforms: [.macOS("12.0"),
                                  .iOS("15.0")],
                      products: [
                        .library(name: "HibiraPush",
                                 targets: ["HibiraPush"]),
                        .library(name: "HibiraChat",
                                 targets: ["HibiraChat"]),
                        .library(name: "HibiraCalls",
                                 targets: ["HibiraCalls"]),
                        .library(name: "HibiraChatUI",
                                 targets: ["HibiraChatUI"]),
                        .library(name: "HibiraWaitingRoom",
                                 targets: ["HibiraWaitingRoom"]),
                        .library(name: "HibiraLiveChat",
                                 targets: ["HibiraLiveChat"])
                      ],
                      dependencies: [
                        .package(url: "https://github.com/Quick/Nimble",
                                 .upToNextMajor(from: "9.2.0")),
                        .package(url: "https://github.com/AliSoftware/OHHTTPStubs",
                                 .upToNextMajor(from: "9.1.0")),
                        .package(url: "https://github.com/stasel/WebRTC",
                                 .upToNextMajor(from: "158.0.0"))
                      ],
                      targets: [
                        .target(name: "HibiraPush"),
                        .target(name: "HibiraChat"),
                        .target(name: "HibiraCalls",
                                dependencies: ["HibiraChat",
                                               .product(name: "WebRTC", package: "WebRTC")]),
                        .target(name: "HibiraChatUI",
                                dependencies: ["HibiraChat"]),
                        .testTarget(name: "HibiraChatUITests",
                                    dependencies: ["HibiraChatUI"]),
                        .target(name: "HibiraWaitingRoom"),
                        .target(name: "HibiraLiveChat"),
                        .testTarget(name: "HibiraLiveChatTests",
                                    dependencies: ["HibiraLiveChat"]),
                        .testTarget(name: "HibiraChatTests",
                                    dependencies: ["HibiraChat"]),
                        .testTarget(name: "HibiraWaitingRoomTests",
                                    dependencies: ["HibiraWaitingRoom"]),
                        .testTarget(name: "HibiraPushTests",
                                    dependencies: ["HibiraPush",
                                                   "Nimble",
                                                   .product(name: "OHHTTPStubs", package: "OHHTTPStubs"),
                                                   .product(name: "OHHTTPStubsSwift", package: "OHHTTPStubs")])
                      ],
                      swiftLanguageVersions: [.v5])
