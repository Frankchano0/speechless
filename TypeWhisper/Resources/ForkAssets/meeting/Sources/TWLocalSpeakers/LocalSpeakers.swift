import FluidAudio
import Foundation

private struct SpeakerTurn: Encodable {
    let speaker: String
    let start: Double
    let end: Double
}

@main
struct LocalSpeakers {
    static func main() async throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.count == 2, arguments[0] == "--prepare-models" {
            let directory = URL(fileURLWithPath: arguments[1], isDirectory: true)
            _ = try await OfflineDiarizerModels.load(from: directory)
            print("说话人模型已就绪。")
            return
        }
        guard [2, 3].contains(arguments.count) else {
            FileHandle.standardError.write(Data("用法：TWLocalSpeakers 音频 模型目录 [人数]\n".utf8))
            exit(2)
        }
        ModelHub.offlineMode = true
        var config = OfflineDiarizerConfig()
        if arguments.count == 3 {
            guard let count = Int(arguments[2]), (2...8).contains(count) else {
                FileHandle.standardError.write(Data("人数必须在 2 到 8 之间。\n".utf8))
                exit(2)
            }
            config.clustering.numSpeakers = count
        }

        let directory = URL(fileURLWithPath: arguments[1], isDirectory: true)
        let models = try await OfflineDiarizerModels.load(from: directory)
        let manager = OfflineDiarizerManager(config: config)
        manager.initialize(models: models)
        let audio = URL(fileURLWithPath: arguments[0])
        let result = try await manager.process(audio)
        let turns = result.segments.filter { $0.qualityScore > 0 }.map {
            SpeakerTurn(speaker: $0.speakerId, start: Double($0.startTimeSeconds), end: Double($0.endTimeSeconds))
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(turns))
    }
}
