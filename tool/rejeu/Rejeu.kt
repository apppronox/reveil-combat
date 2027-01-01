import com.apppronox.reveil_combat.*
import java.io.File

/** Rejoue de vraies soirées minute par minute, comme le ferait le téléphone. */
fun check(ok: Boolean, what: String) { if (!ok) { println("ÉCHEC : $what"); System.exit(1) } }

fun hm(t: Long) = String.format("%02d:%02d", t / 3600000 % 24, t / 60000 % 60)

fun main(args: Array<String>) {
    val a = Bout("1", "Alex Pereira", "Serguei Pavlovich", "main"); val b = Bout("2", "Diego Lopes", "Charles Oliveira", "main")
    val card = listOf(a, b)
    for (s in listOf("Pereira def. Pavlovich via KO R2", "PEREIRA KNOCKS OUT PAVLOVICH!!", "Alex Pereira wins by TKO over Pavlovich"))
        check(LiveCore.tells(s, a, card), s)
    for (s in listOf("I think Pereira beats Pavlovich", "Pereira vs Pavlovich, who wins?", "Pereira wins round 1 over Pavlovich",
        "Pereira def. Pavlovich. Lopes vs Oliveira now", "Pereira vs Pavlovich is starting",
        "Taking Pereira here, Pavlovich gets finished", "I REALLY wanna see Pereira get knocked out by Pavlovich")) check(!LiveCore.tells(s, a, card), s)
    val m = 60_000L; val t0 = 1_800_000_000_000L
    val many = (0..3).map { Bout("f$it", "Aa Red$it", "Bb Blue$it", if (it < 2) "prelims" else "main") }
        .mapIndexed { i, x -> Bout(x.id, "Aa Red" + "abcd"[i], "Bb Blue" + "abcd"[i], x.section) }
    val times = mapOf("prelims" to t0, "main" to t0 + 120 * m)
    val none = Progress(0, t0)
    fun end(i: Int, at: Long) = mapOf(i to listOf(Post(at, LiveCore.query(many[i]).replace(" ", " def. "))))
    val one = LiveCore.advance(many, none, t0, end(0, t0 + 9 * m), t0 + 10 * m)
    check(one.done == 1 && one.at == t0 + 9 * m, "fin du premier combat")
    check(LiveCore.alertAt(many, one, times, 1, 10 * m, t0 + 10 * m) == t0 + 10 * m, "le suivant sonne tout de suite")
    check(LiveCore.alertAt(many, one, times, 0, 10 * m, t0 + 10 * m) == null, "un combat fini ne sonne pas")
    val two = LiveCore.advance(many, one, t0, end(1, t0 + 30 * m), t0 + 31 * m)
    check(LiveCore.alertAt(many, two, times, 2, 10 * m, t0 + 31 * m) == t0 + 110 * m, "la carte principale attend son heure")
    check(LiveCore.advance(many, none, t0, end(1, t0 + 30 * m), t0 + 31 * m).done == 0, "un seul post ne saute pas un combat")
    check(LiveCore.advance(many, none, t0, end(0, t0 + 9 * m), t0 + 8 * m).done == 0, "pas de post du futur")
    println("Exemples simples : ok")
    if (args.isEmpty()) return
    var seen = 0; var total = 0; var impossible = 0; var falseEnd = 0
    for (f in File(args[0]).listFiles()!!.sortedBy { it.name }) {
        val lines = f.readLines()
        val start = lines[0].split('\t')[1].toLong()
        val bouts = lines.filter { it.startsWith("B\t") }.map { it.split('\t') }
        val c = bouts.map { Bout(it[1], it[2], it[3], "x") }
        val posts = lines.filter { it.startsWith("P\t") }.map { it.split('\t', limit = 4) }.groupBy({ it[1].toInt() }, { Post(it[2].toLong(), it[3]) })
        var p = Progress(0, start); val ends = LongArray(c.size); val told = arrayOfNulls<String>(c.size)
        var now = start
        while (now < start + 9 * 3600000L) {
            val q = LiveCore.advance(c, p, start, posts, now)
            if (q.done > p.done) { ends[q.done - 1] = now
                told[q.done - 1] = posts[q.done - 1]?.firstOrNull { it.time == q.at }?.text }
            p = q; now += 2 * 60000L
        }
        println("## ${lines[0].split('\t')[2]}")
        var prev = start
        for (i in c.indices) {
            total++
            val fight = bouts[i][4].toLong() * 1000
            val note = if (ends[i] == 0L) "non vu" else {
                seen++
                val gap = ends[i] - prev; val bad = gap + 2 * 60000 < fight
                if (bad) impossible++
                prev = ends[i]
                "${hm(ends[i])}  écart ${gap / 60000} min, combat ${fight / 60000} min${if (bad) "  <<< IMPOSSIBLE" else ""}"
            }
            println("  ${LiveCore.query(c[i]).padEnd(28)} $note   ${told[i]?.take(110) ?: ""}")
        }
    }
    println("BILAN : $seen combats vus sur $total, $impossible incohérents")
}
