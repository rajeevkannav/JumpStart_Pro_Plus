package dev.jumpstartproplus.android

import java.io.File
import java.net.URI

/**
 * Test helper: the `open_externally` rules from the bundled path configuration
 * (`app/src/main/assets/json/configuration.json`), matched the way Hotwire
 * matches them (regex search against the URL path).
 */
object BundledPathConfiguration {

    val file: File by lazy {
        listOf(
            File("src/main/assets/json/configuration.json"),
            File("app/src/main/assets/json/configuration.json")
        ).first { it.isFile }
    }

    /** Patterns of every rule whose properties set `"open_externally": true`. */
    val openExternallyPatterns: List<Regex> by lazy {
        val json = file.readText()
        val rule = Regex("""\{\s*"patterns"\s*:\s*\[(.*?)]\s*,\s*"properties"\s*:\s*\{(.*?)}""", RegexOption.DOT_MATCHES_ALL)
        val openExternally = Regex(""""open_externally"\s*:\s*true""")
        val quoted = Regex(""""((?:[^"\\]|\\.)*)"""")

        rule.findAll(json)
            .filter { openExternally.containsMatchIn(it.groupValues[2]) }
            .flatMap { match -> quoted.findAll(match.groupValues[1]).map { it.groupValues[1] } }
            .map { Regex(it.replace("\\\\", "\\")) }
            .toList()
    }

    fun opensExternally(location: String): Boolean {
        val path = URI(location).path.orEmpty()
        return openExternallyPatterns.any { it.containsMatchIn(path) }
    }
}
