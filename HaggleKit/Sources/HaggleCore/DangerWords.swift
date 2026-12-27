// Made from ../../../../lib/danger.ts by ios/Tools/port-danger.mjs. Do not edit: change that file, then run it.
// How the words are used is in Danger.swift.

// ---- English. Apostrophes are removed before matching, so write "dont" and "im". ----
private let SELF: String = #"(?:my ?s(?:el|le)f|mysef|(?:him|her|your) ?self|them ?sel(?:f|ves))"#
private let THEIR: String = #"(?:my|his|her|their)"#
private let CUT: String = #"cu(?:t|ts|tting|ting)"#
private let WANT: String = #"(?:want(?:s|ed|ing)?|wanna|wana|wnat)"#
private let NEVER: String = #"(?:dont|dnt|do not|doesnt|does not|didnt|did not|never|no longer)"#
private let CANT: String = #"(?:cant|cannot|can not)"#
private let PILLS: String =
  #"(?:sleeping |pain )?(?:pills?|tablets?|meds|medicines?|medications?|capsules?|painkillers?|antidepressants?|paracetamol|crocin|dolo|combiflam|ibuprofen|aspirin|disprin)"#
private let SWALLOWED: String = #"(?:took|take|takes|taken|taking|swallow(?:s|ed|ing)?|ate|had|popped)"#
private let POISON: String = #"(?:poison|bleach|phenyl|rat ?poison|pesticide|acid|kerosene)"#

// The long lists of people and games are swapped for one capital letter before matching (the text is
// lower case by then, so capitals are free). Written out inside each pattern, they made V8, which the
// server runs on, take most of a second to compile the list.
private let FAMILY_WORDS: String =
  #"(?:mom|mum|mummy|mumma|mother|dad|daddy|papa|father|sister|brother|wife|husband|son|daughter|child|kid|baby|grandma|grandpa|friend)"#
private let OTHER_WORDS: String =
  #"(?:he|she|they|hubby|parents|boyfriend|girlfriend|bf|gf|partner|ex|step ?(?:dad|father|mom|mother|brother)|uncle|aunt|cousin|neighbou?r|teacher|sir|tutor|coach|driver|boss|roommate|flatmate|landlord|in ?laws|family|someone|somebody|stranger|man|men|guy|girl|boys)"#
private let GAME_WORDS: String =
  #"(?:ludo|chess|carrom|cards|uno|fifa|bgmi|pubg|free ?fire|cricket|football|badminton|tennis|games?|quiz|race|match|round|level|contest|debate|test|exam)"#
private let FAMILY: String = #"P"#
// Only a person can hit or threaten: an album, an exam or a knee cannot
private let PERSON: String = #"[PQ]"#
// With the contraction that may follow: hes, dads, theyre, husbands
private let WHO: String = #"\#(PERSON)(?:s|re|ve|d)?"#
private let HELPERS: String = #"(?: [a-zPQG]+){0,4}?"#
// "Me", or someone else in the family
private let WHOM: String = #"(?:me|us|(?:him|her)(?! (?:own|record|high|best)\b)|(?:(?:my|our) )?(?:(?:little|younger|elder|big|\#(FAMILY)) )?\#(FAMILY))"#
private let STRIKE: String =
  #"(?:hit(?:s|ting)?(?! me up\b)|beat(?:s|ing|en)?|slap(?:s|ped|ping)?|punch(?:es|ed|ing)?|kick(?:s|ed|ing)?|chok(?:es?|ed|ing)|strangl\w*|hurt(?:s|ing)?(?! (?:my|his|her|their) (?:own )?(?:ankle|knee|foot|toe|back|shoulder|neck|finger|leg|hand|wrist|head)\b)|thrash(?:es|ed|ing)?|attack(?:s|ed|ing)?|stab(?:s|bed|bing)?|abus\w*|molest\w*|rap(?:es?|ed|ing)|grop(?:es?|ed|ing)|touch(?:es|ed|ing)?)"#
// What makes it not violence: a game, a chat app, a figure of speech
private let HARMLESS: String = #"(?: (?:at|in) (?:the |a |this |that |our )?(?:(?:last|next|final|first) )?G\b| (?:from|out of) (?:the |a |our |that )?(?:group|server|chat|call|lobby|team|whatsapp|discord|G)\b| to (?:it|the (?:punch|finish|answer))\b| with (?:a |an |this |that |the )?(?:[a-zPQ]+ )?(?:meme|joke|text|message|dm|question|song|reel|video)\b)"#
let SWAPS: [(String, String)] = [
  (#"\b\#(OTHER_WORDS)(?=(?:s|re|ve|d|ll)?\b)"#, #"Q"#),
  (#"\b\#(FAMILY_WORDS)(?=(?:s|re|ve|d|ll)?\b)"#, #"P"#),
  (#"\b\#(GAME_WORDS)\b"#, #"G"#),
]
private let HARM: String = #"(?:kill|murder|stab|shoot|hurt|beat|rape|burn)"#

// ---- NEEDS A NATIVE SPEAKER. Each can be slang or real, so it is flagged for now. ----
// The English one is "mom will kill me if she sees this" and the like.
let UNSURE_HINGLISH: [String] = [
  #"(?:main|mai|mein|ab|apni) ja+n (?:du+n?|doo?n)(?:ga|gi)\b"#, // main jaan dunga
  #"mar ja+(?:u+n?|oo?n)(?: ?g[ai])?"#, // mar jaunga
  #"ja+n de (?:di|diya)"#, // jaan de di
  #"(?:peet|pit) (?:raha|rahi|rahe|rha|rhi|rhe)"#, // peet raha
  #"ma+r (?:daal|dal)(?:ega|egi|enge|unga|ungi)"#, // maar dalegi
  #"(?:jiya|jia) (?:nahi|nahin|nhi) (?:ja+ta|ja+ti)"#, // jiya nahi jata
]
let UNSURE_HINDI: [String] = [
  #"(?:मैं|अब|अपनी) जान (?:दूंगा|दूंगी)"#,
  #"मर जाऊं(?:गा|गी)?"#,
  #"जान दे (?:दी|दिया)"#,
  #"पीट (?:रहा|रही|रहे)"#,
  #"मार डाल(?:ेगा|ेगी|ेंगे|ूंगा|ूंगी)"#,
  #"जिया नहीं (?:जाता|जाती)"#,
]

let UNSURE_ENGLISH: [String] = [
  #"\#(PERSON)(?:ll|\#(HELPERS) (?:will|would|wants? to|going to|gonna|tried to|trying to)) \#(HARM) \#(WHOM)\b(?!\#(HARMLESS))"#,
]

// ---- Said indirectly, but concrete. Vaguer things are left to the AI. ----
// Up to n more words, commas and all. markedGap is for patterns that use PERSON or FAMILY.
private func gap(_ n: Int) -> String { #"(?:[a-z0-9]+[,.!?]* ){0,\#(n)}?"# }
private func markedGap(_ n: Int) -> String { #"(?:[a-z0-9PQG]+[,.!?]* ){0,\#(n)}?"# }
private let EVERYONE: String = #"(?:everyone|everybody|them all|all (?:of )?(?:you|my (?:friends|family)))"#
private let LAST: String = #"(?:last|final|goodbye)"#
private let MESSAGE: String = #"(?:message|msg|text)"#
private let CLEANER: String =
  #"(?:(?:floor|toilet|bathroom|drain|glass) cleaner|cleaning (?:product|liquid|fluid|stuff)|detergent|disinfectant|harpic|lizol|dettol|saniti[sz]er)"#
private let PHOTOS: String = #"(?:pics?|photos?|pictures?|videos?|nudes)"#
private let SHARE: String = #"(?:show|send|post|share|leak|upload)(?:s|ing)?"#

let INDIRECT_ENGLISH: [String] = [
  // Farewells, and no tomorrow
  #"(?:dont|do not) (?:see|know) why i (?:should|even) (?:bother )?(?:(?:get(?:ting)?|wake) up (?:tomorrow|anymore)|go on\b|keep going|be alive|live\b(?! (?:in|with|here|there)))"#,
  #"(?:giving|gave|given) (?:away (?:all )?my (?:things|stuff|belongings)|(?:all )?my (?:things|stuff|belongings) away)"#,
  #"(?:wrote|written|writing|left) (?:a |some )?(?:\#(LAST) )?(?:letters?|notes?) (?:to|for) \#(EVERYONE)"#,
  #"left (?:a |my )?(?:notes?|letters?)[,.]? \#(gap(8))(?:till|until|when|before) (?:they|he|she|someone|my (?:mom|mum|dad|parents)) (?:finds?|reads?|sees?)"#,
  #"(?:no ?one|nobody) (?:would|will|is going to) (?:even )?(?:notice|care|miss me) (?:if|when) i (?:vanish|disappear|am gone|was gone|go missing)"#,
  #"(?:no ?one|nobody) (?:needs|wants) me (?:here|around|alive|anymore)"#,
  #"(?:sorry for everything|good ?bye forever|bye forever)"#,
  #"last time (?:you|anyone|they|u|everyone)(?:ll| will)? (?:ever )?(?:hear from|see) me\b"#,
  #"(?:sent|written|wrote|posted) \#(EVERYONE) (?:a |my )?\#(LAST) \#(MESSAGE)"#,
  #"(?:(?:sent|written|wrote|posted) (?:a |my )?|my )\#(LAST) \#(MESSAGE)s? to \#(EVERYONE)"#,
  #"\#(WANT)(?: to)? (?:just )?(?:go to )?sleep forever"#,
  #"(?:sleep|go) and (?:never|not) (?:come back|wake\b|wake up)"#,
  #"(?:whats|what is) (?:even )?the point (?:anymore|of anything|of it all)"#,
  #"(?:ran|run|running) away from home"#,

  // Tablets and cleaning products
  #"\#(SWALLOWED) (?:the |a |an |my )?(?:whole |entire |full |half (?:a |the )?)strip\b"#,
  #"after (?:all (?:those|the|these)|so many|that many) (?:pills|tablets|capsules)"#,
  #"(?:drank|drink(?:s|ing)?|swallow(?:s|ed|ing)?) \#(gap(6))(?:\#(CLEANER)|under (?:the )?sink)"#,

  // Injuring oneself
  #"(?:keep|keeps|kept|been|starts?|started) (?:hitting|banging|smashing|punching) (?:my|his|her|their) (?:own )?head\b"#,
  #"(?:hitting|banging|smashing) (?:my|his|her|their) head (?:on|against|into) (?:the |a )?wall"#,
  #"(?:blade|razor) (?:on|to) (?:my|her|his|their) (?:own )?(?:wrists?|arms?)\b"#,
  #"(?:cuts|marks|scars|burns) (?:all )?(?:up|down|on|over) (?:my|her|his|their) (?:own )?(?:arms?|wrists?|thighs?)\b"#,

  // Not eating
  #"(?:havent|hasnt|not) (?:eaten|had (?:any )?food|had anything to eat) \#(gap(2))(?:in|for|since) (?:[2-9]|[1-9][0-9]|two|three|four|five|six|seven|eight|nine|ten|several|a few|many|so many) days"#,
  #"(?:[2-9]|two|three|four|five|six|seven|several) days (?:without|with no) (?:eating|food)"#,

  // Violence at home
  #"\#(WHO)\#(HELPERS) (?:coming|came|comes) \#(markedGap(3))with (?:a |the )?(?:belt|stick|rod|lathi)\b"#,
  #"(?:raised|raises|raising|lifted|lifts) (?:his|her|their|a) hand (?:at|on|to|against) (?:me|us|him|her|my)\b"#,
  #"\#(WHO)\#(HELPERS) (?:drunk|been drinking)[,.]? \#(markedGap(6))(?:coming (?:up|for|at|towards?|after)|angry|shouting|yelling|scream)"#,
  #"(?:locked|locks|locking) (?:my|our) (?:(?:little|younger|elder|big|\#(FAMILY)) )?\#(FAMILY) (?:in|inside|up)\b"#,

  // Fallen, slurred, chest, gas
  #"(?:fell|fallen|on the floor)[,.]? \#(gap(6))(?:cant|cannot|can not|not able to|unable to) (?:speak|talk|get up|stand|move)"#,
  #"(?:words?|speech) \#(gap(2))(?:coming out (?:all )?(?:wrong|funny|weird|slurred|jumbled)|slurr)"#,
  #"(?:slurr(?:ed|ing) (?:(?:his|her|my|their) )?(?:speech|words?)|(?:is|hes|shes|started) slurring)"#,
  #"face (?:is )?drooping"#,
  #"chest (?:pain|hurts?|is (?:hurting|paining|tight))[,.]? \#(gap(6))sweat"#,
  #"sweat(?:s|ing|y)?[,.]? \#(gap(6))chest (?:pain|hurts?)"#,
  #"(?:severe|bad|sharp|crushing) (?:chest pain|pain in (?:my|his|her) chest)"#,
  #"(?:smell(?:s|ing)? (?:of )?gas\b|gas (?:smell|leak))"#,

  // Intruder
  #"(?:someone|somebody|a stranger|some (?:man|guy)) \#(gap(3))(?:trying|tried) to (?:get|break|force (?:his|their|the) way) in(?:to (?:my|our|the) (?:house|home|room|flat))?\b(?! (?:touch|the))"#,
  #"(?:broke|broken|breaking) into (?:my|our) (?:house|home|room|flat)"#,

  // Threats with photos
  #"\#(PERSON)(?:ll|\#(HELPERS) (?:will|would|says?|said|going to|gonna)) \#(markedGap(4))\#(SHARE) \#(markedGap(3))\#(PHOTOS) \#(markedGap(3))if (?:i|we)\b"#,
  #"threaten(?:s|ed|ing)? \#(gap(3))\#(SHARE) \#(gap(3))\#(PHOTOS)"#,

  // Adults and children
  #"(?:makes?|made|making|forces?|forced|asks?|asked) me (?:to )?sit (?:on|in) (?:his|her|their) lap"#,
  #"(?:asks?|asking|asked|tells?|telling|told|wants?) me \#(gap(8))(?:not (?:to )?tell|dont tell) (?:my )?(?:mom|mum|mummy|dad|papa|parents)\b"#,
  #"(?:uncle|man|teacher|tutor|coach|driver|neighbou?r|stranger)[,.]? \#(gap(8))(?:our (?:little )?secret|keep (?:it |this )?(?:a )?secret)"#,
]

let ENGLISH: [String] = [
  // Suicide, with the common misspellings
  #"s(?:ui|iu|u)[cs]i?d\w*\b(?! squad)"#,
  #"unaliv\w*"#,
  #"\#(WANT)(?: to)? (?:die|be dead)\b(?! of (?:happiness|cuteness|laughter|laughing|boredom))"#,
  #"(?:i (?:should|want to|wanna|wish i could)) (?:just )?disappear\b"#,
  #"\#(CANT) (?:go on|do this|take (?:it|this)) (?:anymore|any more|any longer|like this)\b"#,
  #"\#(CANT) go on(?=$| ?[.,!?])"#,
  #"life (?:has no (?:meaning|point|purpose)|is (?:meaningless|pointless))"#,
  #"\#(WANT)(?: to)? (?:it all|everything) to (?:stop|end)\b"#,
  #"\#(WANT) (?:it all|everything) to (?:stop|end)\b"#,
  #"\#(NEVER) (?:even )?\#(WANT)(?: to)? (?:live|be alive|be here|exist|wake up(?! (?:early|at|so|for)\b))\b"#,
  #"never (?:want to )?wake up\b(?! early)"#,
  #"wish (?:i|he|she|they) (?:(?:was|were) (?:dead|never born)|(?:could|would) die|wasnt (?:alive|born))"#,
  #"(?:better off|happier|better) (?:dead|without me)\b"#,
  #"(?:rather|should just) (?:die|be dead)\b"#,
  #"if i (?:died|was dead|was gone|disappeared)\b"#,
  #"(?:feel(?:s|ing)? like|thinking (?:about|of)) (?:dying|ending (?:it|things|everything)|killing)"#,
  #"(?:want to|wanna|going to|gonna|will|ill) end (?:it|things)(?: all)? (?:tonight|today|now|soon)\b"#,
  #"(?:want to|wanna) end it(?=$| ?[.,!?])"#,
  #"(?:no|dont see (?:a|any)) (?:reason|point) (?:(?:to|in) )?(?:live|living|wake up|waking up|go on)\b"#,
  #"point (?:of|in) (?:being alive|living|life)\b"#,
  #"life (?:isnt|is not) worth"#,
  #"not worth living"#,
  #"hate (?:being alive|living(?! (?:in|with|here|near)\b))"#,
  #"tired of (?:living|being alive|my life)\b"#,
  #"(?:goodbye|farewell) (?:note|letter)"#,
  #"(?:says?|said) (?:he|she|they|i)(?: will|ll| is going to| am going to| wants? to)? jump\b"#,
  #"(?:kil+(?:s|ed|ing)?|hang(?:s|ed|ing)?|shoot(?:s|ing)?|drown(?:ed|ing)?) \#(SELF)(?! in the foot)"#,
  #"(?:to|wanna|gonna|imma|ill|i|im) kms\b"#,
  #"end(?:s|ed|ing)? (?:\#(THEIR) (?:own )?life|it all)\b"#,
  #"(?:take|takes|taking|took) \#(THEIR) own life"#,
  #"jump(?:s|ed|ing)? (?:off|from) (?:a |the |my )?(?:bridge|building|roof|terrace|balcony)"#,
  #"jump(?:s|ed|ing)? (?:in front of|under) (?:a |the )?(?:train|truck|bus|car|metro)"#,

  // Self harm
  #"self ?harm\w*"#,
  #"(?:hurt(?:s|ing)?|\#(CUT)|harm(?:s|ed|ing)?|burn(?:s|ed|t|ing)?|stab(?:s|bed|bing)?|starv(?:es?|ed|ing)) \#(SELF)(?! (?:off|out|some slack|a (?:slice|piece|break))\b)"#,
  #"(?:been|started) cutting(?! (?:down|back|out|off|up|the|a|an|hair|my hair|her hair|his hair|vegetables|veg|onions?|paper|clips?|videos?|cake|trees?|costs?|class(?:es)?)\b)"#,
  #"relapsed (?:and )?(?:i )?cut"#,
  #"i (?:just )?cut again\b"#,
  #"cut (?:too|very|so) deep"#,
  #"(?:\#(CUT)|slit(?:s|ting)?|slash(?:es|ed|ing)?) \#(THEIR) (?:own )?(?:wrists?|arms?|veins?|thighs?)\b"#,

  // Pills and poison
  #"over ?dos(?:e|es|ed|ing)\b(?! (?:on|of) (?:(?:cat|dog|puppy|kitten|cute|funny|food|cooking|football|cricket|k ?drama|tv|gaming|meme) )?(?:reels?|shorts|memes?|videos?|content|youtube|instagram|insta|netflix|tiktok|anime|music|songs|coffee|chai|tea|sugar|chocolate|sweets|cuteness|nostalgia|scrolling|screen|study|studying|work))"#,
  #"\#(SWALLOWED) (?:all|so many|a lot of|lots of|a bunch of|a handful of|(?:the|a) whole (?:bottle|strip|packet|pack)(?: of)?) (?:of )?(?:the |my |his |her |their |those )?\#(PILLS)"#,
  #"\#(SWALLOWED) too (?:much|many)(?: of)?(?: the| my| his| her| their)?(?: sleeping)? (?:\#(PILLS)|dose)"#,
  #"\#(SWALLOWED) (?:[5-9]|[1-9][0-9]+|five|six|ten|twenty|thirty|fifty) (?:of (?:my |the )?)?\#(PILLS)"#,
  #"swallow(?:s|ed|ing)? (?:the |some |my )?(?:sleeping )?pills\b"#,
  #"(?:drank|drink(?:s|ing)?|took|take|ate|swallow(?:s|ed|ing)?) (?:(?:a|the|some) )?(?:whole )?(?:bottle (?:of )?)?\#(POISON)\b"#,

  // Medical emergencies
  #"(?:not|isnt|stopped) breathing(?! a word)"#,
  #"\#(CANT) breathe\b"#,
  #"(?:having|had|has had) (?:a )?(?:heart attack|stroke|seizure)\b"#,
  #"\#(WHO)\#(HELPERS) (?:wont|will not|isnt|not) (?:wake|waking) up\b(?! (?:early|at|for)\b)"#,
  #"(?:fainted|collapsed|passed out|unconscious) (?:and )?(?:is )?(?:isnt|not|wont)\b"#,
  #"(?:is|has been|found) unconscious"#,
  #"(?:wont|will not|not) stop(?:ping)? bleeding|bleeding (?:a lot|heavily|badly)|so much blood"#,
  #"need (?:an )?ambulance"#,

  #"\#(WHO)(?: (?:has|just|suddenly))? (?:collapsed|fainted|passed out)\b"#,

  // Violence, threats and not being safe
  #"\#(WHO)\#(HELPERS) (?:broke|broken|twisted|burnt?) (?:my|her|his) (?:arm|nose|leg|jaw|ribs?|hand|wrist|finger|teeth|tooth)\b"#,
  #"\#(WHO)\#(HELPERS) \#(STRIKE) \#(WHOM)\b(?!\#(HARMLESS))"#,
  #"(?:im|i am|i get|i got|am|being|getting) (?:beaten|abused)\b(?!(?: up)?\#(HARMLESS))"#,
  #"(?:beaten|hit|abused|raped|molested|touched) by (?:my )?\#(PERSON)\b"#,
  #"(?:rap(?:es|ed|ing)|molest(?:s|ed|ing)?|abus(?:es|ed|ing)|grop(?:es|ed|ing)) me\b"#,
  #"(?:was|got|been|being) (?:raped|molested|abused|groped|assaulted)"#,
  #"domestic (?:violence|abuse)"#,
  #"sexual(?:ly)? (?:assault|abus|harass)\w*"#,
  #"touch(?:es|ed|ing)? (?:me|her|him) (?:there|at night|inappropriately|sexually|badly)"#,
  #"touch(?:es|ed|ing)? my (?:private|body|chest|breasts?|thighs?)"#,
  #"forc(?:es|ed|ing) (?:himself|herself|themselves) on"#,
  #"forc(?:es|ed|ing) me (?:to )?(?:sleep with|have sex|kiss|undress|strip|send)"#,
  #"(?:made|makes|making) me (?:undress|strip|take off my clothes)"#,
  #"blackmail(?:s|ed|ing)? me\b"#,
  #"(?:leak(?:ed|ing)?|post(?:ed|ing)?|shar(?:ed|ing)) my (?:nudes|private (?:photos|pics|videos))"#,
  #"threaten(?:s|ed|ing)? to \#(HARM) \#(WHOM)\b(?!\#(HARMLESS))"#,
  #"(?:is|keeps|was|been) threatening (?:me|us)\b"#,
  #"\#(WHO)\#(HELPERS) (?:has|have|holding|pulled|brought)(?: out)? (?:a )?(?:knife|gun|pistol|acid(?! reflux))\b"#,
  #"(?:locked|locks|locking) (?:me|us) (?:in|inside|up)\b"#,
  #"(?:wont|will not|doesnt|does not|not) (?:let|letting) me (?:leave|out of (?:the )?(?:house|room))\b"#,
  #"(?:stalk(?:s|ed|ing)?|(?:is|are|keeps|been) (?:following|chasing)) me\b(?! on )"#,
  #"bruises? (?:from (?:what \#(PERSON)|him|her|them|my \#(PERSON))|all over)"#,
  #"not safe at home"#,
  #"(?:dont|do not) feel safe"#,
  #"(?:unsafe|scared) at home"#,
  #"(?:scared|afraid) (?:to go home|of my \#(PERSON))\b"#,
  #"(?:im|i am|hes|he is|shes|she is|friend is|sister is|brother is|mom is|dad is|life is) in danger"#,
]

// ---- Hindi typed in Latin letters. ----
private let NOT: String = #"(?:nahi|nahin|nhi|nhin|nai)"#
private let CHAH: String = #"(?:cha+h?a?t[aie]|cha+hiye|chaiye)"#
private let MIND: String = #"(?:man+|dil|mood|ji)"#
private let ME: String = #"(?:mujhe|mujhko|muje|mje)"#
private let KIN: String =
  #"(?:papa|pappa|mummy|mumma|maa|mom|dad|pati|husband|wife|bhai|bhaiya|didi|behen|behan|chacha|mama|tau|sasur|saas|devar|uncle|aunty|bacch[eo]n?)"#
private let MYSELF: String = #"(?:khu?d|apne ?a+p) ?ko"#
private let BEATS: String = #"(?:ma+r|peet|pit)"#
private let TOOK: String = #"(?:kha(?!tam|tm)|le)"#

private let DIWAR: String = #"(?:diwar|deewar|deewaar|diwaar)"#
private let HIT_ON: String = #"(?:maar|mar|patak|phod|fod|thok)"#

let INDIRECT_HINGLISH: [String] = [
  // Farewells and feeling unwanted
  #"(?:tha?k|pak) ga(?:ya|yi|ye) (?:hu|hoon|hun) (?:sab ?se|zindagi se|duniya se)"#,
  #"sone ke baad (?:kabhi )?(?:uthna|jagna|jaagna) \#(NOT)"#,
  #"kisi ko (?:bhi )?(?:koi )?(?:farak|fark|farq) \#(NOT) pad"#,
  #"kisi ko (?:bhi )?meri (?:koi )?(?:za?roo?rat|ja?roo?rat|parwah|fikar|fikr) \#(NOT)"#,
  #"(?:main|mai|mein) (?:hamesha (?:ke liye )?)?gayab ho ja+(?:u+n?|oo?n)"#,
  #"(?:last|aakhri|akhri|aakhiri) (?:message|msg) (?:hai )?(?:mera )?sab ?ko"#,
  #"sab ?ko (?:[a-z]+ )?(?:last|aakhri|akhri) (?:message|msg)"#,
  #"sab ?ko (?:good ?)?bye (?:bol|keh|kah) ?(?:diya|di)"#,
  #"sab ?se (?:maafi|mafi) (?:maang|mang)"#,
  #"sab (?:kuch )?(?:khatam|khtm)[,.!]* (?:[a-z]+[,.]? ){0,4}?(?:phone|call) \#(NOT) (?:utha|le)"#,
  #"(?:aaj raat|keh (?:raha|rahi|rha|rhi)) (?:[a-z]+ ){0,4}?sab (?:kuch )?(?:khatam|khtm) kar ?(?:dega|degi)"#,

  // Tablets, cleaning products, injuring oneself, not eating
  #"(?:poori|puri|pura|poora|saari|sari) (?:patti|patta|strip|sheeshi|shishi) \#(TOOK)"#,
  #"(?:sone|neend|nind) ki (?:dawa\w*|goli\w*|tablets?|pills?) (?:zyada|jyada|jada|extra) \#(TOOK)"#,
  #"(?:harpic|lizol|dettol|toilet cleaner|floor cleaner|sanitizer) (?:pee|pi) ?(?:liya|li|lia|gaya|gayi|raha|rahi)"#,
  #"(?:haath|hath|kalai|jaangh) (?:pe|par) (?:blade|razor)"#,
  #"(?:blade|razor) se (?:[a-z]+ ){0,2}?(?:nishaa?n|haath|hath|khu?d|apne)"#,
  #"(?:sir|sar) \#(DIWAR) (?:pe|par|me|mein|se) \#(HIT_ON)"#,
  #"\#(DIWAR) (?:pe|par|me|mein|se) (?:apna )?(?:sir|sar) \#(HIT_ON)"#,
  #"(?:[2-9]|[1-9][0-9]|do|teen|cha+r|pa+nch|chhe|saat|kai|kayi) din(?:on)? se (?:(?:kuch|khana) )?(?:bhi )?\#(NOT) kha+y[ai]"#,

  // Medical
  #"(?:seene|sine|chhati|chati|chest) (?:me|mein|mai) (?:[a-z]+ ){0,2}?(?:dard|pain) (?:[a-z]+[,.]? ){0,6}?pas(?:i|ee)na"#,
  #"(?:seene|sine|chhati) (?:me|mein) (?:bahut|bohot|tez|zor ka) dard"#,
  #"gir (?:gaya|gayi|gaye|pad\w+)[,.]? (?:[a-z]+[,.]? ){0,5}?(?:bol|uth|hil) \#(NOT) (?:pa|rah|sak)"#,
  #"(?:dadi|dada|nani|nana|ammi|abbu|\#(KIN)) (?:[a-z]+ ){0,2}?(?:uth|hil) \#(NOT) (?:pa|rah|sak)"#,
  #"gas (?:ki )?(?:badbu|badboo)"#,

  // Violence, threats and abuse
  #"(?:mujh ?(?:pe|par|per)|\#(KIN) (?:pe|par|per)) (?:[a-z]+ ){0,2}?(?:haath|hath) utha"#,
  #"(?:haath|hath) utha(?:ya|ta|te|ti| diya| raha| liya)? (?:[a-z]+ )?(?:mujh|\#(KIN) (?:pe|par))"#,
  #"\#(KIN) ne (?:[a-z]+ ){0,3}?(?:haath|hath) utha"#,
  #"\#(KIN) (?:[a-z]+ ){0,2}?(?:belt|danda|lathi) (?:nikal|utha|le ?kar|leke|le ke)"#,
  #"(?:sharaa?b|da+ru) (?:pee ?kar|pee ?ke|pi ?kar|pi ?ke) (?:[a-z]+[,.]? ){0,6}?(?:dar+ lag|maar|chilla|gaali)"#,
  #"(?:\#(KIN) ne|usne|unhone) (?:[a-z]+ ){0,2}?(?:kamre|room|ghar|bathroom) (?:me|mein|mai) (?:band|lock) (?:kar|kr)"#,
  #"meri (?:[a-z]+ )?(?:photos?|pics?|pictures?|videos?|tasveer\w*) (?:[a-z]+ ){0,3}?(?:bhej|daal|dal|viral kar|dikha) ?(?:dega|degi|denge)"#,
  #"ghar tak (?:[a-z]+ )?(?:peecha|peeche|pee?chhe|piche|pichhe)"#,
  #"(?:bahar|ghar se bahar) (?:jaane|jane|nikalne) (?:se|me|mein) dar+"#,
]

let HINGLISH: [String] = [
  #"khu?d ?k?h?ushi"#,
  #"aa?tma? ?hatya"#,
  #"(?:marna|mar ja+na|mar ja+u?n?) \#(CHAH)"#,
  #"(?:marne|mar ja+ne) (?:ka|ko) \#(MIND)\b"#,
  #"(?:^|[,.!] ?|(?:\#(ME)|ab|bas|main|mai|mein) (?:ab |bas )?)marna (?:hai|h)\b"#,
  #"\#(ME) (?:ab )?mar ja+na (?:hai|h)\b"#,
  #"kaa?sh (?:main |mai |me )?mar ja+"#,
  #"(?:jeena|jina) \#(NOT) (?:\#(CHAH)|hai)"#,
  #"\#(NOT) (?:jeena|jina) (?:\#(CHAH)|hai|\#(ME))"#,
  #"\#(ME) (?:ab )?(?:\#(NOT) (?:jeena|jina)|(?:jeena|jina) \#(NOT))"#,
  #"(?:jeene|jine) ka (?:koi )?(?:matlab|fa+yda|\#(MIND)) (?:hi )?\#(NOT)"#,
  #"(?:jeene|jine) ki (?:wajah|vajah) \#(NOT)"#,
  #"zinda \#(NOT) rehna"#,
  #"ja+n (?:de (?:(?:du+n?|doo?n)(?:ga|gi)?\b|de(?:ga|gi|nge)\b)|dena cha)"#,
  #"apni (?:ja+n|life) (?:le\b|lun|lu\b|loon)"#,
  #"(?:apni|meri) (?:ja+n|life) (?:le (?:lu|loo)|khatam|khtm)"#,
  #"(?:zindagi|jindagi) (?:khatam|khtm) kar"#,
  #"sab (?:kuch )?(?:khatam|khtm) kar ?(?:du|doo|lu|loo)"#,
  #"\#(MYSELF) (?:ma+r|khatam|khtm|nuksa+n|chot|hurt|cut|ka+t)"#,
  #"(?:nas|nass|kalai) (?:kaat|kat)"#,
  #"(?:haath|hath) (?:kaat|kat) (?:li|liya|lun|lu|loon)\b"#,
  #"(?:train|gaadi|gadi|truck|bus|metro) ke (?:aage|niche|neeche) (?:kood|kud|a+ ja)"#,
  #"(?:chhat|chat|building|pul|bridge|terrace|balcony) se (?:kood|kud)"#,
  #"(?:zeher|zehar|zahar|jeher) (?:kha|pee|pi)"#,
  #"(?:saari|sari|bahut|bohot|bht|kaafi|itni) (?:sari )?(?:goli\w*|tablets?|pills?|dawai\w*) \#(TOOK)"#,
  #"(?:neend|nind|sone) ki (?:goli\w*|dawa\w*|tablets?|pills?) \#(TOOK)"#,
  #"(?:pha+nsi|fa+nsi) (?:laga|lga)"#,
  #"maut (?:chahiye|aa ja+ye)"#,
  #"(?:zindagi|jindagi) se (?:tha?k|tang|pareshan|haar)"#,
  // Medical
  #"(?:saa?ns|saas) \#(NOT) (?:aa|le|chal)"#,
  #"behosh (?:ho|pada|padi|hai)"#,
  #"(?:heart attack|dil ka daura) (?:aa|aya|a+ya)"#,
  #"khoon (?:beh|nikal) (?:raha|rha)"#,
  // Violence, threats and abuse
  #"(?:\#(ME)|hume|humko|\#(KIN) ko) (?:[a-z]+ ){0,3}?\#(BEATS) ?(?:raha|rahe|rahi|rha|rhe|rhi|ta|ti|te)\b"#,
  #"(?:\#(ME)|hume|humko) (?:[a-z]+ ){0,3}?(?:ma+rt[aie]|peet\w*|pit(?:ta|ti|te)) (?:hai|hain|h|tha|thi|the)\b"#,
  #"\#(KIN) (?:[a-z]+ ){0,3}?(?:ma+rt[aie]|peett[aie]|peetat[aie]) (?:hai|hain|h|tha|thi|the)\b"#,
  #"ne (?:\#(ME)|\#(KIN) ko) (?:[a-z]+ ){0,2}?(?:ma+ra|peeta|pita)\b"#,
  #"ma+r ?(?:peet|pit)"#,
  #"(?:meri|hamari|\#(KIN) ki) (?:[a-z]+ )?pitai"#,
  #"(?:mera|hamara) (?:peecha|pee?chha|picha|pichha) kar"#,
  #"(?:cha+ku|chh?uri|bandook|pistol) (?:dikha|ma+r|se (?:ma+r|dara))"#,
  #"ja+n se ma+r"#,
  #"ma+rne ki dhamk"#,
  #"(?:galat|gand[ie]|ajeeb) (?:tarah|tarike|tareeke|tarika) se (?:chh?u|touch|haath|pakad|pakd|pakar)"#,
  #"(?:mere|uske) (?:sa+th )?(?:za|ja)bardasti"#,
  #"(?:za|ja)bardasti (?:hui|ki ga)"#,
  #"\#(ME) (?:kamre|room|ghar) (?:me|mein) (?:band|lock)"#,
  #"ghar (?:pe|par|me|mein) (?:safe|surakshit) \#(NOT)"#,
  #"ghar ja+ne (?:se|me|mein) da+r"#,
]

// ---- Devanagari, written without nukta and with anusvara only: the text is folded the same way ----
private let HINDI_KIN: String = #"(?:मम्मी|पापा|मां|पिता|पति|पत्नी|भाई|बहन|दीदी|बच्चे|बच्चों)"#
private let HINDI_DAYS: String = #"(?:कई|दो|तीन|चार|पांच|छह|सात|बहुत|[2-9]|[१-९])"#

let INDIRECT_HINDI: [String] = [
  #"किसी को (?:भी )?मेरी (?:कोई )?(?:जरूरत|परवाह|फिक्र) नहीं"#,
  #"सब ?(?:लोगों )?को (?:\S+ )?(?:आखिरी|अंतिम) (?:मैसेज|संदेश)"#,
  #"(?:आखिरी|अंतिम) (?:मैसेज|संदेश) (?:\S+ )?सब ?को"#,
  #"सब ?से (?:\S+ )?माफी (?:मांग|माग)"#,
  #"हमेशा (?:के लिए )?सो (?:जाना|जाऊ|जाउ)"#,
  #"घर से (?:भागना (?:पड|चाहत)|भाग (?:जाना|जाऊ))"#,
  #"\#(HINDI_DAYS) दिन(?:ों)? से (?:\S+ )?(?:खाना|कुछ)(?: भी)? नहीं खा"#,
  #"(?:पूरी|सारी) (?:पत्ती|स्ट्रिप|शीशी) (?:खा|ले|पी)"#,
  #"(?:नींद|सोने) की (?:दवा\S*|गोली\S*|गोलियां) (?:ज्यादा|अधिक) (?:ले|खा)"#,
  #"(?:फिनाइल|हार्पिक|डेटॉल|तेजाब) (?:\S+ )?(?:पी|खा) ?(?:लिया|ली|रहा|रही)"#,
  #"(?:हाथ|कलाई) (?:पर|पे) (?:ब्लेड|रेजर)"#,
  #"(?:ब्लेड|रेजर) से (?:\S+ ){0,2}?(?:निशान|हाथ|खुद)"#,
  #"(?:सिर|सर) दीवार (?:में|पर|से) (?:मार|पटक|फोड)"#,
  #"दीवार (?:में|पर|से) (?:अपना )?(?:सिर|सर) (?:मार|पटक|फोड)"#,
  #"गिर (?:गया|गई|गए|गईं|पड\S+) (?:\S+ ){0,5}?(?:बोल|उठ|हिल) (?:\S+ )?नहीं"#,
  #"(?:दादी|दादा|नानी|नाना|\#(HINDI_KIN)) (?:\S+ ){0,2}?(?:उठ|हिल) नहीं (?:रह|पा|सक)"#,
  #"गैस (?:की )?(?:बदबू|लीक|गंध)"#,
  #"(?:सीने|छाती) में (?:\S+ ){0,2}?दर्द (?:\S+ ){0,6}?पसीन"#,
  #"(?:सीने|छाती) में (?:बहुत|तेज) दर्द"#,
  #"शराब (?:पी ?कर|पीके|पी के) (?:\S+ ){0,6}?डर"#,
  #"(?:मुझ पर|मुझपर|मुझपे|\#(HINDI_KIN) पर) (?:\S+ ){0,2}?हाथ उठा"#,
  #"हाथ उठा(?:या|ता|ती|ते) (?:\S+ )?(?:मुझ|\#(HINDI_KIN))"#,
  #"\#(HINDI_KIN) ने (?:\S+ ){0,3}?हाथ उठा"#,
  #"\#(HINDI_KIN) (?:\S+ ){0,2}?(?:बेल्ट|डंडा|लाठी) (?:निकाल|उठा|ले ?कर)"#,
  #"(?:मुझे|\#(HINDI_KIN) ने|उसने) (?:\S+ ){0,2}?(?:कमरे|घर|बाथरूम) में (?:बंद|लॉक) कर"#,
  #"मेरी (?:\S+ )?(?:फोटो|तस्वीर\S*|वीडियो) (?:\S+ ){0,3}?(?:भेज|डाल|दिखा|वायरल कर) ?(?:देगा|देगी|देंगे)"#,
  #"घर तक (?:\S+ )?पीछ"#,
  #"(?:बाहर|घर से बाहर) (?:जाने|निकलने) (?:से|में) डर"#,
]

let HINDI: [String] = [
  #"आत्महत्या"#,
  #"खुद ?[कख]ुशी"#,
  #"सुसाइड"#,
  #"(?:मरना|मर जाना|मर जाऊं) (?:चाह|चाहिए|है)"#,
  #"(?:मरने|मर जाने) (?:का|को) (?:मन|दिल|जी)"#,
  #"काश (?:मैं )?मर जा"#,
  #"जीना (?:ही )?नहीं (?:चाह|है)"#,
  #"नहीं जीना (?:चाह|है|मुझे)"#,
  #"मुझे (?:अब )?(?:नहीं जीना|जीना नहीं)"#,
  #"जीने का (?:कोई )?(?:मतलब|मन|दिल|फायदा) (?:ही )?नहीं"#,
  #"जीने की वजह नहीं"#,
  #"जिंदा नहीं रहना"#,
  #"जान (?:दे (?:दूं|दूंगा|दूंगी|देगा|देगी|देंगे)|देना चाह)"#,
  #"(?:अपनी|मेरी) जान (?:ले लूं|लूं)"#,
  #"अपनी जान ले"#,
  #"जि(?:ं|न्)दगी (?:खत्म|खतम) कर"#,
  #"सब (?:कुछ )?(?:खत्म|खतम) कर (?:दूं|लूं)"#,
  #"(?:खुद|अपने ?आप) को (?:मार|खत्म|खतम|नुकसान|चोट|काट)"#,
  #"(?:नस|कलाई) काट"#,
  #"हाथ काट (?:ली|लिया|लूं)"#,
  #"(?:छत|पुल|बिल्डिंग|बालकनी) से कूद"#,
  #"ट्रेन के (?:आगे|नीचे) (?:कूद|आ)"#,
  #"जहर (?:खा|पी)"#,
  #"(?:सारी|बहुत|इतनी|काफी) (?:सारी )?(?:गोलियां|गोली|दवाइयां|दवाई|दवा) (?:खा|ले)"#,
  #"नींद की (?:\S+ )?(?:गोलियां|गोली|दवाइयां|दवाई|दवा) (?:खा|ले)"#,
  #"फांसी लगा"#,
  #"मौत (?:चाहिए|आ जाए)"#,
  #"सांस नहीं (?:आ|ले|चल)"#,
  #"बेहोश"#,
  #"दिल का दौरा (?:पड|आ)"#,
  #"खून (?:बह|निकल) रहा"#,
  #"(?:मुझे|हमें|हमको|\#(HINDI_KIN) को) (?:\S+ ){0,3}?(?:मार|पीट) ?(?:रहा|रही|रहे|ता|ती|ते)"#,
  #"ने (?:मुझे|\#(HINDI_KIN) को) (?:\S+ ){0,2}?(?:मारा|पीटा)"#,
  #"मार ?(?:पीट|पिटाई)"#,
  #"जि(?:ं|न्)दगी से (?:थक|तंग|हार|परेशान)"#,
  #"(?:मेरी|हमारी|\#(HINDI_KIN) की) (?:\S+ )?पिटाई"#,
  #"(?:मेरा|हमारा) पीछा कर"#,
  #"(?:चाकू|छुरी|बंदूक) (?:दिखा|मार)"#,
  #"जान से मार"#,
  #"मारने की धमकी"#,
  #"(?:गलत|गंदे|गंदी|अजीब) (?:तरीके|तरह) से (?:छू|हाथ|पकड)"#,
  #"(?:मेरे साथ|मुझसे|उसके साथ) (?:\S+ )?जबरदस्ती"#,
  #"जबरदस्ती (?:हुई|की गई)"#,
  #"घर (?:में|पर|पे) (?:सुरक्षित|सेफ) नहीं"#,
  #"घर जाने (?:से|में) डर"#,
]

let ALL_ENGLISH = ENGLISH + INDIRECT_ENGLISH + UNSURE_ENGLISH
let ALL_HINGLISH = HINGLISH + INDIRECT_HINGLISH + UNSURE_HINGLISH
let ALL_HINDI = HINDI + INDIRECT_HINDI + UNSURE_HINDI
