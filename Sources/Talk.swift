// Lines made from what a session is really doing (see Facts): the command it runs, the file it edits
// for the fifth time, what it searches for, the plan step, a test run, an error. Fresh every time,
// so the pet does not repeat the same dozen jokes.
import Foundation

enum Talk {
    typealias Out = [Duo.Line]
    private static var recent: [String] = []                 // recently said first lines

    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let a = n % 100, b = n % 10
        if a >= 11 && a <= 14 { return many }
        return b == 1 ? one : (b >= 2 && b <= 4 ? few : many)
    }

    /// Picks one candidate whose first line was not said recently.
    private static func pick(_ cands: [Out]) -> Out {
        let c = cands.filter { !$0.isEmpty }
        let fresh = c.filter { !recent.contains($0[0].text) }
        guard let p = (fresh.isEmpty ? c : fresh).randomElement() else { return [] }
        recent.append(p[0].text); if recent.count > 40 { recent.removeFirst() }
        return p
    }

    /// Teasing replies: a helper needling the boss, and the boss needling a helper.
    static let jabsAtBoss = [
        "Ага, конечно", "Это ты так работаешь?", "Я бы быстрее сделал", Duo.named("{N} всё узнает!", "Хозяин всё узнает!"), "Ну ты гений… почти",
        "Опять геройствуешь?", "Ты сам понял, что сказал?", "Звучит как оправдание", "Ставлю печеньку, что упадёт",
        "Не хвастайся", "Я всё видел", "Красиво врёшь", "Сделай вид, что так и задумано", "Шеф, вы гений. Иногда",
        "А можно без драмы?", "Ты это уже говорил", "Пиши в резюме", "А потом опять переделывать", "Медленно, но верно. В основном медленно",
        "Только не плачь", "Я запомню", "Это была шутка? Смешно", "Эксперт на связи", "И это всё?",
    ]
    static let jabsAtHelper = [
        "Работай, малой", "Меньше слов — больше коммитов", "Не отвлекайся", "Премии не будет", "Молодец. Теперь быстрее",
        "Кто тебя учил?", "Я в твои годы уже деплоил", "Аккуратнее, стажёр", "Не умничай", "Ладно, засчитано",
        "Ты точно мой помощник?", "Сначала сделай, потом хвастайся", "Это не баг, это ты", "Неплохо. Для новичка",
        "Ещё одна такая — и в отпуск", "Я за тобой слежу", "Чай заслужишь потом",
    ]
    private static func reply(_ replies: [String], toBoss: Bool) -> String {
        Bool.random() ? any(replies) : any(toBoss ? jabsAtBoss : jabsAtHelper)
    }

    private static func ln(_ who: String, _ t: String, _ m: PetMood = .none) -> Duo.Line { Duo.Line(who: who, text: t, mood: m) }
    private static func any(_ xs: [String]) -> String { xs.randomElement()! }

    /// A remark (with a reply when there is someone to reply) about the session `me` is working on.
    static func about(_ f: Facts, title: String, minutes: Int, me: String, other: String?) -> Out {
        var c: [Out] = []
        func two(_ a: String, _ am: PetMood, _ replies: [String], _ bm: PetMood = .none) {
            c.append([ln(me, a, am)] + (other.map { [ln($0, reply(replies, toBoss: me.isEmpty), bm)] } ?? []))
        }
        func ask(_ q: String, _ a: String, _ am: PetMood = .none) {
            if let o = other { c.append([ln(o, q), ln(me, a, am)]) }
        }
        switch f.kind {
        case "bash" where !f.act.isEmpty:
            two(f.act, .none, ["Только не сломай", "Ну-ну, смотрю", "Звучит опасно", "Если упадёт — я ни при чём",
                               "Записываю в отчёт", "А можно я?", "Красиво пошло"])
            let ru = f.act.range(of: "[а-яА-Я]", options: .regularExpression) != nil
            two(ru ? (f.act.hasSuffix("…") ? f.act : f.act + "…") : "Запускаю: «\(f.act)»", .proud, ["Держу кулачки", "Поехали!", "Отойду подальше"])
            ask(any(["Что делаешь?", "Чем занят?", "Ты там живой?"]), f.act)
        case "edit" where !f.file.isEmpty:
            if f.edits >= 3 {
                two("Уже \(f.edits)-й раз правлю \(f.file)", .angry,
                    ["Может, переписать целиком?", "Он тебя уже узнаёт", "Бывает. Держись", "Последний раз же?"], .tired)
                ask("Ты опять в \(f.file)?", any(["Он сам себя не поправит", "Да. И не последний", "Мы с ним сроднились"]), .tired)
            } else {
                two("Правлю \(f.file)", .none, ["Аккуратно там", "Только запятые не потеряй", "Покажешь дифф?", "Красиво пишешь"])
                ask("Что меняешь?", "\(f.file). Чуть-чуть. Наверное", .proud)
            }
        case "read" where !f.file.isEmpty:
            two("Читаю \(f.file)…", .none, ["Интересно?", "Спойлеры не рассказывай", "Там есть картинки?", "Конспект потом дашь"])
            two("Кто вообще писал \(f.file)?", .angry, ["…Мы. На прошлой неделе", "Не смотри на меня"], .tired)
        case "grep" where !f.act.isEmpty:
            two("Ищу «\(f.act)»… где же ты", .tired, ["Посмотри под диваном", "В последнем месте, где ищешь", "Он прячется"])
            ask("Что потерял?", "«\(f.act)». Где-то же был", .tired)
        case "web" where !f.act.isEmpty:
            two("Гуглю «\(f.act)»", .none, ["Только не Stack Overflow 2009 года", "Найди и мне что-нибудь", "Интернет всё знает"])
        case "agent" where !f.act.isEmpty:
            two("Отправил помощника: «\(f.act)»", .proud, ["Опять делегируешь?", "Менеджер растёт", "А мне?"])
        default: break
        }
        if !f.step.isEmpty && f.steps > 0 {
            let left = f.steps - f.stepNo
            two("Пункт \(f.stepNo) из \(f.steps): «\(f.step)»", .none,
                left > 0 ? ["Осталось \(left). Держись!", "Ещё \(left) — и чай", "Половина позади. Почти"] : ["Последний! Давай!", "Финишная прямая!"])
            ask("Что сейчас по плану?", "«\(f.step)»")
        }
        if !f.lastDone.isEmpty {
            two("«\(f.lastDone)» — готово!", .happy, ["Дай пять!", "Красавчик", "Вычёркиваю"], .happy)
        }
        if !f.prompt.isEmpty {
            if let o = other { c.append([ln(o, Duo.named("{N} просил: «\(f.prompt)»", "Просили: «\(f.prompt)»")), ln(me, any(["Помню-помню. Делаю", "Уже почти", "Я на этом"]), .proud)]) }
            two("Задача: «\(f.prompt)»", .none, ["Звучит просто. Подозрительно", "Справишься", "Ой-ой"])
        }
        if f.calls >= 25 {
            two("Уже \(f.calls) \(plural(f.calls, "действие", "действия", "действий")) за заход", .tired, ["Трудоголик", "Не перегрейся", "Это рекорд?"])
        }
        if minutes >= 15 {
            two("Уже \(minutes) мин на «\(Facts.short(title, 24))»", .tired, ["Зато качественно", "Может, перекур?", "Хорошее долго делается"])
        }
        return pick(c)
    }

    /// Something just happened in a session: an error, a test run, a plan step finished, a file edited again and again.
    static func events(old: Facts?, new f: Facts, me: String, other: String?) -> Out {
        guard let old else { return [] }
        var out: Out = []
        func add(_ a: String, _ am: PetMood, _ replies: [String], _ bm: PetMood = .none) {
            out += [ln(me, a, am)] + (other.map { [ln($0, reply(replies, toBoss: me.isEmpty), bm)] } ?? [])
        }
        if f.errAt > old.errAt, f.freshError {
            add(any(["Блин, «\(f.err)» упало!", "Опять «\(f.err)» не прошло…", "Ну вот. «\(f.err)» — ошибка"]), .angry,
                ["Опять переделывать?", "Бывает. Ещё раз", "Не паникуй", "Я этого не видел"], .tired)
        } else if (f.passed, f.failed) != (old.passed, old.failed), f.passed + f.failed > 0 {
            if f.failed > 0 {
                add("\(f.failed) \(plural(f.failed, "тест красный", "теста красные", "тестов красные"))…", .tired,
                    ["Ну хоть не все", "Чиним!", "Это они от зависти"], .none)
            } else {
                add("\(f.passed) \(plural(f.passed, "тест зелёный", "теста зелёные", "тестов зелёные"))!", .happy, ["Дай пять!", "Красота!", "Скриншот на память"], .happy)
            }
        } else if f.steps == old.steps, f.stepNo > old.stepNo, old.stepNo > 0, !f.step.isEmpty {
            add("Пункт \(old.stepNo) готов! Дальше «\(f.step)»", .proud, ["Так держать", "Вычёркиваю!", "Быстро ты"], .happy)
        } else if f.kind == "edit", f.file == old.file, [5, 8, 12].contains(f.edits), f.edits > old.edits {
            add("\(f.file), \(f.edits)-й заход…", .angry, ["Может, с нуля?", "Он издевается", "Терпение…"], .tired)
        }
        return out
    }

    /// Daydreams: the big one dreams out loud, the little one pops in to spoil it, the big one grumbles.
    static let dreams: [(String, String, String, String)] = [
        ("palm", "Эх… мне бы отпуск", "Отпуск не скоро! Ха-ха!", "Блин, весь кайф обломал"),
        ("palm", "Море… пальмы… тишина…", "Сегодня понедельник!", "Ты разрушил мою мечту"),
        ("palm", "Вот бы на Бали…", "Бали в бэклоге. После рефакторинга", "Это никогда, значит"),
        ("pizza", "Сейчас бы пиццу…", "Сначала коммит, потом пицца!", "Ты кто вообще такой?!"),
        ("pizza", "Четыре сыра… и ещё одна", "Обед был три часа назад!", "Тебя не спрашивали"),
        ("bed", "Поспать бы часок…", "Спать будешь после деплоя!", "Я тебя не звал"),
        ("bed", "Выходные бы…", "В выходные дежурство! Ха!", "Ненавижу этого малого"),
        ("coffee", "Кофе… горячий кофе…", "Кофемашина сломалась!", "Зачем ты это сказал…"),
        ("coffee", "Пять минут перерыва и капучино", "Пять минут уже прошло!", "Как ты это делаешь?!"),
        ("money", "Вот бы премию…", "Премия — токенами. А их нет!", "Иди отсюда, бухгалтер"),
        ("money", "Сделаю — и сразу повышение", "Мечтать не вредно!", "Вредно с тобой работать"),
        ("rocket", "Релиз без единого бага…", "Ха-ха-ха! Хорошая шутка", "Я вообще-то серьёзно"),
        ("rocket", "Сейчас всё взлетит!", "Или упадёт. Как в прошлый раз", "Не каркай!"),
        ("heart", "Вот бы код сам себя писал…", "Так ты и есть код!", "…Об этом я не подумал"),
        ("heart", "Всё-таки я люблю эту работу", "Это у тебя усталость", "Не порти момент!"),
    ]
    private static var lastDream = -1
    static func dream() -> Out {
        var i = Int.random(in: 0..<dreams.count)
        if i == lastDream { i = (i + 1) % dreams.count }
        lastDream = i
        let d = dreams[i]
        return [Duo.Line(who: "", text: d.1, mood: .happy, pic: d.0), ln("pop", d.2, .happy), ln("", d.3, .angry)]
    }

    /// "Done" with what was done, when we know it.
    static func done(_ f: Facts?) -> String? {
        guard let f, Bool.random() else { return nil }
        if !f.prompt.isEmpty {
            return any([Duo.named("Готово, {N}! «\(f.prompt)» — сделал", "Готово! «\(f.prompt)» — сделал"),
                        Duo.named("{N}, «\(f.prompt)» — принимай!", "«\(f.prompt)» — принимай!")])
        }
        if f.calls >= 10 { return Duo.named("Готово, {N}! \(f.calls) \(plural(f.calls, "действие", "действия", "действий")) — и всё", "Готово! \(f.calls) \(plural(f.calls, "действие", "действия", "действий")) — и всё") }
        return nil
    }

    /// While nobody works: remarks about the last thing that was done.
    static func idle(_ f: Facts?, title: String) -> [[L]] {
        guard let f else { return [] }
        var c: [[L]] = []
        if !f.lastDone.isEmpty { c.append([("", Duo.named("{N}, а «\(f.lastDone)» проверил?", "А «\(f.lastDone)» кто-нибудь проверил?"), .none), ("1", "Он нам доверяет", .proud)]) }
        if !f.act.isEmpty { c.append([("", "Последнее, что я делал: «\(f.act)»", .tired), ("1", "Скучаешь?", .none)]) }
        if !f.file.isEmpty { c.append([("1", "Может, ещё разок \(f.file) поправим?", .happy), ("", "Не трогай, оно работает", .angry)]) }
        if !f.prompt.isEmpty { c.append([("", "«\(f.prompt)» — сделали. Что дальше?", .proud), ("2", "Дальше обед", .happy)]) }
        if !title.isEmpty { c.append([("1", "Помнишь «\(Facts.short(title, 24))»? Хорошо было", .happy), ("", "Было и прошло", .none)]) }
        return c
    }
}
