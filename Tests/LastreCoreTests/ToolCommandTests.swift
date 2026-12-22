import Foundation
import Testing
@testable import LastreCore

@Suite struct ToolCommandTests {
    private let home = URL(filePath: "/Users/dev")

    private func invocation(_ command: ToolCommand, _ extra: [String] = []) -> [String] {
        command.invocation(executable: URL(filePath: "/opt/tools/bin/\(command.binary)"), home: home, extraArguments: extra)
    }

    private let path = "PATH=/opt/tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"

    @Test func everyCommandHasItsExactInvocation() {
        #expect(invocation(.uvCacheClean) == [
            path, "UV_CACHE_DIR=/Users/dev/.cache/uv", "UV_LOCK_TIMEOUT=10", "/opt/tools/bin/uv", "cache", "clean",
        ])
        #expect(invocation(.npmCacheClean) == [
            path, "npm_config_cache=/Users/dev/.npm", "/opt/tools/bin/npm", "cache", "clean", "--force",
        ])
        #expect(invocation(.brewCleanup) == [
            path, "HOMEBREW_NO_AUTOREMOVE=1", "HOMEBREW_NO_AUTO_UPDATE=1", "/opt/tools/bin/brew", "cleanup",
        ])
        #expect(invocation(.pubCacheClean) == [
            path, "PUB_CACHE=/Users/dev/.pub-cache", "/opt/tools/bin/dart", "pub", "cache", "clean", "--force",
        ])
        #expect(invocation(.bunCacheRemove) == [
            path, "BUN_INSTALL_CACHE_DIR=/Users/dev/.bun/install/cache", "/opt/tools/bin/bun", "pm", "cache", "rm",
        ])
    }

    @Test func extraArgumentsGoLast() {
        #expect(invocation(.brewCleanup, ["--dry-run"]).suffix(2) == ["cleanup", "--dry-run"])
    }

    @Test func candidatesIncludeEachToolsOwnFolder() {
        #expect(ToolCommand.uvCacheClean.candidates(home: home).contains("/Users/dev/.cargo/bin/uv"))
        #expect(ToolCommand.bunCacheRemove.candidates(home: home).contains("/Users/dev/.bun/bin/bun"))
        #expect(ToolCommand.pubCacheClean.candidates(home: home).contains("/Users/dev/flutter/bin/dart"))
        #expect(ToolCommand.brewCleanup.candidates(home: home).first == "/opt/homebrew/bin/brew")
    }
}
