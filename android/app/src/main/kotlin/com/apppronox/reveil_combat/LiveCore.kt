package com.apppronox.reveil_combat

import java.text.Normalizer

class Bout(val id: String, val red: String, val blue: String, val section: String, val title: Boolean = false)
class Post(val time: Long, val text: String)

/** Ce que l'on sait de la soirée : [done] combats terminés, le dernier à l'heure [at]. */
class Progress(val done: Int, val at: Long)

/**
 * Suit une soirée à partir de posts publics, sans rien garder ni afficher du résultat.
 * Kotlin pur, sans Android : rejoué sur de vraies soirées par tool/rejeu.
 */
object LiveCore {
    private const val MIN = 60_000L
    private const val PAUSE = 6 * MIN      // entre la fin d'un combat et le début du suivant
    private const val SLOT = 25 * MIN      // un combat et sa pause, estimation un peu courte
    private const val SHORTEST = 5 * MIN   // deux fins de combat ne peuvent pas être plus proches

    private val suffixes = setOf("jr", "jr.", "junior", "sr", "ii", "iii")

    fun plain(s: String): String = Normalizer.normalize(s, Normalizer.Form.NFD)
        .replace(Regex("\\p{M}+"), "").lowercase().replace('ł', 'l').replace('ø', 'o').replace('’', '\'')

    fun last(name: String): String =
        plain(name).split(' ').filter { it.isNotBlank() && it !in suffixes }.lastOrNull() ?: plain(name)

    private fun has(text: String, name: String): Boolean {
        val n = last(name)
        val forms = if ('-' in n) listOf(n, n.substringAfterLast('-')) else listOf(n)
        return forms.any { Regex("(?<![a-z])${Regex.escape(it)}(?![a-z])").containsMatchIn(text) }
    }

    private fun both(text: String, b: Bout) = has(text, b.red) && has(text, b.blue)

    private val result = Regex(
        "\\b(def|defeat|defeats|defeated|beats|beat|wins|won|kos|ko|ko'd|tko|tkos|submits|submitted|submission|" +
            "finishes|finished|finish|stops|stopped|stoppage|decision|knocks|knocked|knockout|ud|sd|taps|tapped|" +
            "chokes|choked|no contest|draw)\\b"
    )
    private val guess = Regex(
        "\\?|\\b(will|gonna|going to|pick|picks|picking|predict|prediction|predictions|i think|i got|i have|if|odds|" +
            "bet|bets|betting|parlay|taking|hedge|sadness|wanna|underdog|favorite|should|could|would|up next|next up|tomorrow|hope|hoping|want|wants|needs|" +
            "preview|staredown|weigh|previously|last time|coming off|lfg|walkout|walking out|starts)\\b"
    )
    private val midFight = Regex(
        "\\b(wins|won|takes|took) (the )?(1st|2nd|3rd|first|second|third|opening|round|rd|r\\d)|\\b10-9\\b|" +
            "\\blooking better\\b|\\bthis .* fight is\\b|\\b20-1[78]\\b|\\bend of (round|r\\d|rd)|\\bround \\d( is)? (over|starts|begins)|^\\W*r(ound )?\\d\\b"
    )

    /** Ce post annonce-t-il la fin de ce combat, et de lui seul ? */
    fun tells(post: String, b: Bout, card: List<Bout>): Boolean {
        val t = plain(post)
        return both(t, b) && result.containsMatchIn(t) && !guess.containsMatchIn(t) &&
            !midFight.containsMatchIn(t) && card.none { it.id != b.id && both(t, it) }
    }

    fun query(b: Bout): String = "${last(b.red)} ${last(b.blue)}"

    /** Combats à surveiller maintenant : celui en cours et les deux suivants, au cas où l'un est annulé. */
    fun watch(card: List<Bout>, p: Progress): List<Int> = (p.done until minOf(p.done + 3, card.size)).toList()

    /** Nouvel état après lecture des posts de [found], rangés par numéro de combat. */
    fun advance(card: List<Bout>, p: Progress, start: Long, found: Map<Int, List<Post>>, now: Long): Progress {
        var done = p.done
        var at = p.at
        for (i in watch(card, p)) {
            val floor = maxOf(start + 3 * MIN, at + SHORTEST * (i - done + 1))
            // Sauter un combat demande deux posts : un seul pourrait être une erreur.
            val posts = (found[i] ?: emptyList())
                .filter { it.time in floor..now && tells(it.text, card[i], card) }.sortedBy { it.time }
            val need = if (i == done) 1 else 2
            if (posts.size >= need) {
                done = i + 1
                at = posts[need - 1].time
            }
        }
        return Progress(done, at)
    }

    /** Début probable du combat [i], jamais avant l'heure de sa partie. Null s'il est passé. */
    fun expect(card: List<Bout>, p: Progress, times: Map<String, Long>, i: Int): Long? {
        if (i < p.done) return null
        var t = p.at + PAUSE
        for (j in p.done..i) {
            val first = j == 0 || card[j - 1].section != card[j].section
            if (first) t = maxOf(t, times[card[j].section] ?: t)
            if (j < i) t += SLOT
        }
        return t
    }

    /** Heure de l'alerte : tout de suite si le combat précédent vient de finir. */
    fun alertAt(card: List<Bout>, p: Progress, times: Map<String, Long>, i: Int, lead: Long, now: Long): Long? {
        val begin = expect(card, p, times, i) ?: return null
        return maxOf(now, begin - lead)
    }
}
