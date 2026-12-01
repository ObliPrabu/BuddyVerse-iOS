import SwiftUI

/// Mirrors JokesActivity: shows a joke, hides the punchline until "Reveal
/// Punchline" is tapped, and "Get Another Joke" draws the next one from a
/// shuffled bag (so jokes don't repeat until the whole pool has been shown
/// once, then it reshuffles and keeps going).
///
/// Turn-based for two people passing the phone: each player gets a batch of
/// 5 jokes, then it automatically hands off to the other player, forever -
/// there's no "round" that ends, just an alternating batch counter.
struct JokesView: View {
    struct Joke: Hashable {
        let setup: String
        let punchline: String
    }

    private static let batchSize = 5

    let selection: GameSelection
    @EnvironmentObject private var router: Router

    private enum Phase {
        case playing
        case handoff
    }

    private let pool: [Joke]
    @State private var remaining: [Joke]
    @State private var current: Joke
    @State private var showPunchline = false
    @State private var currentPlayer = 1
    @State private var jokesThisBatch = 1
    @State private var phase: Phase = .playing
    @State private var showFeedback = false
    @State private var showReport = false

    init(selection: GameSelection) {
        self.selection = selection
        // Started from the Welcome screen's Kindness section? Then use the kindness-themed jokes.
        let pool = (selection.gameType.hasPrefix("KIND_") ? KindnessContent.jokes : Self.allJokes).map(Self.splitJoke)
        self.pool = pool
        var shuffled = pool.shuffled()
        let first = shuffled.isEmpty ? Joke(setup: "Tap the button for a joke!", punchline: "") : shuffled.removeLast()
        _remaining = State(initialValue: shuffled)
        _current = State(initialValue: first)
    }

    // activity_jokes.xml: solid #4CAF50 background, no dark-mode override, so
    // this looks identical regardless of the app's theme setting.
    private let screenBg = Color(hex: 0x4CAF50)
    private let punchlineColor = Color(hex: 0xFFF59D)
    private let revealButtonBg = Color(hex: 0xFFC107)
    private let buttonTextDark = Color(hex: 0x333333)
    // #AADDDDDD - a light gray at ~67% alpha, not plain white-with-opacity.
    private let backButtonBg = Color(hex: 0xDDDDDD, opacity: 170.0 / 255.0)

    var body: some View {
        ZStack {
            screenBg.ignoresSafeArea()

            switch phase {
            case .playing: playingView
            case .handoff: handoffView
            }
        }
        .sheet(isPresented: $showFeedback) { FeedbackSheetView(gameType: "JOKES") }
        .sheet(isPresented: $showReport) { ReportSheetView(gameType: "JOKES") }
    }

    private var handoffView: some View {
        VStack(spacing: 0) {
            Text("\u{1F4E3}")
                .font(.system(size: 60))
                .padding(.bottom, 16)
            Text("Pass the phone to Player \(currentPlayer)!")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.bottom, 8)
            Text("Get ready for the next batch of jokes.")
                .font(.system(size: 18))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.bottom, 40)

            Button {
                phase = .playing
            } label: {
                Text("Player \(currentPlayer)'s Turn - Start")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(screenBg)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .padding(.bottom, 10)

            HStack(spacing: 10) {
                Button {
                    router.pop()
                } label: {
                    Text("Back")
                        .font(.system(size: 14))
                        .foregroundColor(buttonTextDark)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(backButtonBg)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)

                Button {
                    router.popToRoot()
                } label: {
                    Text("Home")
                        .font(.system(size: 14))
                        .foregroundColor(buttonTextDark)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(backButtonBg)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button {
                    showFeedback = true
                } label: {
                    Text("Feedback")
                        .font(.system(size: 14))
                        .foregroundColor(buttonTextDark)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(backButtonBg)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)

                Button {
                    showReport = true
                } label: {
                    Text("Report")
                        .font(.system(size: 14))
                        .foregroundColor(buttonTextDark)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(backButtonBg)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 10)
        }
        .padding(.horizontal, 20)
    }

    private var playingView: some View {
            // Root LinearLayout uses android:gravity="center", which centers
            // the whole content block vertically (not just top-aligned).
            VStack(spacing: 0) {
                Text("Jokes")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.bottom, 10)

                Text("Player \(currentPlayer)'s Turn")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(punchlineColor)
                    .padding(.bottom, 4)

                Text("Joke \(jokesThisBatch) of \(Self.batchSize)")
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.bottom, 30)

                Text(current.setup)
                    .font(.system(size: 22))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .padding(.bottom, 15)

                Text(current.punchline)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(punchlineColor)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .opacity(showPunchline ? 1 : 0)
                    .padding(.bottom, 40)

                // Android's btnRevealPunchline is set to GONE (removed from
                // layout, not just hidden) once tapped.
                if !showPunchline {
                    Button {
                        showPunchline = true
                    } label: {
                        Text("Reveal Punchline")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(buttonTextDark)
                            .frame(maxWidth: .infinity)
                            .frame(height: 60)
                            .background(revealButtonBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 10)
                }

                Button {
                    showNextJoke()
                } label: {
                    Text("Get Another Joke")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(screenBg)
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .padding(.bottom, 10)

                HStack(spacing: 10) {
                    Button {
                        router.pop()
                    } label: {
                        Text("Back")
                            .font(.system(size: 14))
                            .foregroundColor(buttonTextDark)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(backButtonBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)

                    Button {
                        router.popToRoot()
                    } label: {
                        Text("Home")
                            .font(.system(size: 14))
                            .foregroundColor(buttonTextDark)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(backButtonBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 10) {
                    Button {
                        showFeedback = true
                    } label: {
                        Text("Feedback")
                            .font(.system(size: 14))
                            .foregroundColor(buttonTextDark)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(backButtonBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showReport = true
                    } label: {
                        Text("Report")
                            .font(.system(size: 14))
                            .foregroundColor(buttonTextDark)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(backButtonBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 20)
    }

    private func showNextJoke() {
        if remaining.isEmpty {
            let justShown = current.setup
            remaining = pool.shuffled()
            // The last element is shown next - never repeat the one just shown.
            if remaining.count > 1, remaining.last?.setup == justShown {
                remaining.swapAt(remaining.count - 1, 0)
            }
        }
        current = remaining.removeLast()
        showPunchline = false

        jokesThisBatch += 1
        if jokesThisBatch > Self.batchSize {
            jokesThisBatch = 1
            currentPlayer = currentPlayer == 1 ? 2 : 1
            phase = .handoff
        }
    }

    // MARK: - Pool building

    // Every built-in joke is written as "Setup? Punchline" - split on the
    // first question mark so we can hide the punchline until revealed.
    private static func splitJoke(_ raw: String) -> Joke {
        if let qIndex = raw.firstIndex(of: "?") {
            let setup = String(raw[...qIndex])
            let punchline = String(raw[raw.index(after: qIndex)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return Joke(setup: setup, punchline: punchline)
        }
        return Joke(setup: raw, punchline: "")
    }

    // MARK: - Built-in joke pool (the only content source - there is no AI
    // generation. Mood/age group intentionally don't scope it, so every entry
    // has to be all-ages-safe.)
    private static let allJokes: [String] = [
        "Why don't scientists trust atoms? Because they make up everything!",
        "What do you call a fake noodle? An Impasta!",
        "Why did the scarecrow win an award? Because he was outstanding in his field!",
        "What do you call a belt made out of watches? A waist of time!",
        "Why don't skeletons fight each other? They don't have the guts.",
        "What do you call cheese that isn't yours? Nacho cheese.",
        "How do you organize a space party? You planet.",
        "Why did the stadium get hot after the game? All of the fans left.",
        "What do you call a pony with a cough? A little hoarse.",
        "Why did the math book look sad? Because it had too many problems.",
        "What do you call a fly without wings? A walk.",
        "What did the ocean say to the beach? Nothing, it just waved.",
        "Why did the golfer wear two pairs of pants? In case he got a hole in one.",
        "Why did the computer go to the doctor? Because it had a virus!",
        "What kind of shoes do ninjas wear? Sneakers!",
        "Why did the chicken cross the playground? To get to the other slide.",
        "What do you call a pig that knows karate? A pork chop!",
        "Why was the equal sign so humble? Because he knew he wasn't greater than or less than anyone else.",
        "What do you call an elephant that doesn't matter? An irrelephant.",
        "Why did the tomato turn red? Because it saw the salad dressing!",
        "What do you call a snobbish criminal going down stairs? A condescending con descending.",
        "Why don't eggs tell jokes? They'd crack each other up.",
        "What did one plate say to the other? Dinner is on me.",
        "Why was six afraid of seven? Because seven eight nine!",
        "What do you call a snowman with a six pack? An abdominal snowman.",
        "What do you call a bear in the rain? A drizzly bear!",
        "Why did the invisible man turn down the job offer? He couldn't see himself doing it.",
        "What did the finger say to the thumb? I'm in glove with you.",
        "Why did the spider get a job in IT? He was a great web designer.",
        "What do you call a dog that does magic tricks? A labracadabrador.",
        "Why did the picture go to jail? Because it was framed!",
        "What do you call a guy with no body and no nose? Nobody knows.",
        "Why don't scientists trust staircases? They're always up to something.",
        "What did the zero say to the eight? Nice belt!",
        "Why did the banana go to the doctor? He wasn't peeling well.",
        "What do you call a boomerang that doesn't come back? A stick.",
        "Why did the student eat his homework? Because the teacher said it was a piece of cake!",
        "What kind of music do planets listen to? Nep-tunes!",
        "Why did the clock go to the principal? It was tock-ing too much.",
        "What do you call a cow with no legs? Ground beef.",
        "Why did the tree go to the dentist? It needed a root canal.",
        "Why did the man put his money in the freezer? He wanted cold hard cash.",
        "What do you call a deer with no eyes? No eye deer.",
        "Why did the robot go on vacation? To recharge his batteries.",
        "What do you call a bee that can't make up its mind? A maybe.",
        "Why did the barber win the race? He knew all the short cuts.",
        "Why did the belt go to jail? For holding up a pair of pants.",
        "Why did the cookie go to the hospital? Because he felt crumb-y.",
        "What do you call a group of unorganized cats? A cat-astrophe.",
        "Why did the strawberry cross the road? Because his mom was in a jam.",
        "Why do bakers work so hard? They knead the dough!",
        "Why did the man run around his bed? To catch up on his sleep.",
        "Why did the orange stop in the middle of the road? It ran out of juice.",
        "What do you call a dinosaur with an extensive vocabulary? A thesaurus.",
        "Why did the candle get married? It found its perfect match.",
        "What do you call a sheep with no legs? A cloud.",
        "What do you call a funny mountain? Hill-arious.",
        "Why did the music teacher need a ladder? To reach the high notes.",
        "Why did the coffee file a police report? It got mugged.",
        "What do you call a bird that can't fly? A penguin.",
        "Why did the math teacher go to the beach? To test the sine and cosine.",
        "What do you call a cow that plays an instrument? A moo-sician.",
        "What do you call a dog that likes to sunbathe? A hot dog.",
        "What do you call a cow with a sense of humor? A laughing stock.",
        "What do you call a pig that is an artist? Pig-asso.",
        "What do you call a sleeping dinosaur? A dino-snore!",
        "Why can't a bicycle stand up by itself? It's two tired!",
        "Why do bees have sticky hair? Because they use honeycombs!",
        "What kind of key opens a banana? A monkey!",
        "Why did the teddy bear say no to dessert? Because she was already stuffed!",
        "What do you call a lazy kangaroo? A pouch potato!",
        "Why are ghosts bad liars? Because you can see right through them!",
        "What has ears but cannot hear? A cornfield!",
        "Why did the cow go to space? To see the Milky Way!",
        "How does the moon cut his hair? Eclipse it!",
        "What do you call a pencil with no point? Pointless!",
        "What do you call a train carrying bubble gum? A chew-chew train!",
        "What is a cat's favorite color? Purr-ple!",
        "Why do birds fly south for the winter? Because it's too far to walk!",
        "What do you call a fish wearing a bowtie? Sofishticated!",
        "Why did the gardener plant light bulbs? He wanted to grow a power plant!",
        "Why was the broom late for work? It over-swept!",
        "What is a vampire's favorite fruit? A neck-tarine!",
        "Why did the chicken join a band? Because it had the drumsticks!",
        "What did one wall say to the other wall? I'll meet you at the corner!",
        "Why did the crab never share? Because he was shellfish!",
        "What do you call a duck that gets all A's? A wise quacker!",
        "Why did the football coach go to the bank? To get his quarterback!",
        "What do you call a snake that is 3.14 meters long? A pi-thon!",
        "What do you call a shoe made from a banana? A slipper!",
        "How much did the pirate pay to get his ears pierced? A buccaneer!",
        "Why can't a leopard hide? Because he's always spotted!",
        "Why can't you give Elsa a balloon? Because she will let it go.",
        "What do you call a bear with no teeth? A gummy bear!",
        "Why did the boy bring a ladder to school? He wanted to go to high school.",
        "Why did the boy bring a flashlight to school? He wanted to be bright.",
        "What do you call a fake story? A tall tale.",
        "Why are fish so smart? Because they live in schools!",
        "What do elves learn in school? The elf-abet!",
        "How does a penguin build its house? Igloos it together!",
        "Why do cows wear bells? Because their horns don't work!",
        "What kind of shoes do frogs wear? Open-toad shoes!",
        "What did the big flower say to the little flower? Hi, bud!",
        "Where do pencils go on vacation? Pencil-vania!",
        "What does a cloud wear under its raincoat? Thunderwear!",
        "Why did the owl invite its friends over? It didn't want to be owl by itself!",
    ]
}
