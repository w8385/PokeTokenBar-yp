import AppKit

/// 포켓몬 스프라이트를 런타임에 받아 로컬(Application Support)에 캐시. 레포/번들에 미포함.
actor SpriteStore {
    static let shared = SpriteStore()
    private static let base = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon"
    private let itemBase = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items"
    private var mem: [String: Data] = [:]
    private var memOrder: [String] = []   // LRU 순서(최근 접근이 뒤). 상한 초과 시 앞(오래된 것)부터 evict
    // 원본 PNG/GIF 바이트의 LRU 상한 — 도감 한 페이지(24칸)보다 넉넉히 유지하되,
    // 세션 중 종 변경으로 무한 누적되지 않게 한다. NSImage 캐시는 SpriteLoader 가 별도로 관리한다.
    private let memLimit = 64
    // Keys the server answered 404 for this session. A back sprite that does not exist is final (use the
    // front one); any other failure is transient and must be retried instead of settling on the front.
    private var confirmedMissing: Set<String> = []
    nonisolated let directory: URL

    init(directory: URL? = nil) {
        let d = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PokeTokenBar/sprites")
        self.directory = d
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    }

    /// 기본 폼은 구캐시 키 그대로 유지. 다른 폼은 폼·이로치·애니메이션을 모두 구분한다.
    /// `back` sprites (the companion turned away) get their own `-back` segment; front keys are unchanged.
    static func cacheKey(speciesID: Int, animated: Bool, shiny: Bool, form: PokemonForm? = nil,
                         back: Bool = false, female: Bool = false) -> String {
        let art = art(speciesID: speciesID, form: form, female: female)
        let name = PokemonForm.assetName(speciesID: art.speciesID, form: art.form)
        let sex = art.femaleFolder ? "f-" : ""
        return "\(name)-\(back ? "back-" : "")\(sex)\(shiny ? "sh" : "")\(animated ? "a" : "s")"
    }

    /// The sprite an individual is drawn with, the same for the still and the animated sprite: a female of a
    /// gender variety draws the variety's own id; another female uses the `female/` folder where the species has one.
    static func art(speciesID: Int, form: PokemonForm?, female: Bool)
        -> (speciesID: Int, form: PokemonForm?, femaleFolder: Bool) {
        if female, let variety = GenderVariety.pokemonID(speciesID: speciesID, gender: .female) {
            return (variety, nil, false)
        }
        let folder = female && PokemonAssets.hasFemaleSprite(speciesID: speciesID, form: form)
        return (speciesID, form, folder)
    }

    /// Whether a female is drawn differently from the default sprite, which is her fallback while hers loads.
    static func usesFemaleSprite(speciesID: Int, female: Bool) -> Bool {
        let art = art(speciesID: speciesID, form: nil, female: female)
        return art.femaleFolder || art.speciesID != speciesID
    }

    /// PokeAPI names form GIFs `201-b`/`492-sky`; static PNGs of separate varieties use the variety
    /// id (`10006.png`), and so do Showdown GIFs (`10193.gif`). Cache files keep the `<id>-<form>` name either way.
    /// Back sprites sit in a `back/` folder in front of `shiny/`, for both GIFs and PNGs.
    static func spriteURL(speciesID: Int, animated: Bool, shiny: Bool, form: PokemonForm? = nil,
                          back: Bool = false, female: Bool = false) -> URL {
        let art = art(speciesID: speciesID, form: form, female: female)
        let speciesID = art.speciesID, form = art.form
        let blackWhite = PokemonAssets.blackWhiteAnimatedIDs.contains(speciesID)
            && !PokemonForm.animatesFromShowdown(speciesID: speciesID, form: form)
        let still = PokemonForm.staticAssetName(speciesID: speciesID, form: form)
        let name = !animated ? still
            : blackWhite ? PokemonForm.assetName(speciesID: speciesID, form: form)
            : PokemonForm.showdownAssetName(speciesID: speciesID, form: form) ?? still
        let path: String
        if !animated {
            path = ""
        } else if blackWhite {
            path = "versions/generation-v/black-white/animated/"
        } else {
            path = "other/showdown/"
        }
        let facing = back ? "back/" : ""
        let color = shiny ? "shiny/" : ""
        let sex = art.femaleFolder ? "female/" : ""
        let ext = animated ? "gif" : "png"
        return URL(string: "\(base)/\(path)\(facing)\(color)\(sex)\(name).\(ext)")!
    }

    func data(speciesID: Int, animated: Bool, shiny: Bool = false, form: PokemonForm? = nil,
              back: Bool = false, female: Bool = false) async -> Data? {
        if animated, !PokemonAssets.hasAnimatedSprite(speciesID: speciesID, form: form, female: female) { return nil }
        let key = Self.cacheKey(speciesID: speciesID, animated: animated, shiny: shiny, form: form,
                                back: back, female: female)
        if let d = mem[key] { touch(key); return d }
        let ext = animated ? "gif" : "png"
        let file = directory.appendingPathComponent("\(key).\(ext)")
        if let d = try? Data(contentsOf: file) { remember(key, d); return d }
        if confirmedMissing.contains(key) { return nil }
        let url = Self.spriteURL(speciesID: speciesID, animated: animated, shiny: shiny, form: form,
                                 back: back, female: female)
        guard let (d, resp) = try? await URLSession.shared.data(from: url) else { return nil }
        let status = (resp as? HTTPURLResponse)?.statusCode
        if back || female, status == 404 { confirmedMissing.insert(key) }
        guard status == 200, !d.isEmpty else { return nil }
        try? d.write(to: file, options: .atomic)   // torn write 방지 — 크래시/강제종료 시 손상 캐시가 남지 않게
        remember(key, d)
        return d
    }

    /// True once the server answered 404 for this sprite in this session.
    func isConfirmedMissing(speciesID: Int, animated: Bool, shiny: Bool, form: PokemonForm?, back: Bool,
                            female: Bool = false) -> Bool {
        confirmedMissing.contains(Self.cacheKey(speciesID: speciesID, animated: animated, shiny: shiny,
                                                form: form, back: back, female: female))
    }

    /// 아이템 스프라이트(정적 PNG, 이름 기반). 포켓몬과 같은 메모리/디스크 캐시 사용(키 "item-<name>",
    /// 포켓몬 파일 "<id>-..." 과 안 겹침). 미제공(404)/오프라인이면 nil → 뷰가 이모지로 폴백.
    func data(itemName: String) async -> Data? {
        let key = "item-\(itemName)"
        if let d = mem[key] { touch(key); return d }
        let file = directory.appendingPathComponent("\(key).png")
        if let d = try? Data(contentsOf: file) { remember(key, d); return d }
        guard let url = URL(string: "\(itemBase)/\(itemName).png"),
              let (d, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200, !d.isEmpty else { return nil }
        try? d.write(to: file, options: .atomic)
        remember(key, d)
        return d
    }

    /// 알 스프라이트(정적, pokemon/egg.png) — 애니메이션 알은 없음. 포켓몬/아이템과 같은 메모리·디스크 캐시(키 "egg").
    func eggData() async -> Data? {
        let key = "egg"
        if let d = mem[key] { touch(key); return d }
        let file = directory.appendingPathComponent("egg.png")
        if let d = try? Data(contentsOf: file) { remember(key, d); return d }
        guard let url = URL(string: "\(Self.base)/egg.png"),
              let (d, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200, !d.isEmpty else { return nil }
        try? d.write(to: file, options: .atomic)
        remember(key, d)
        return d
    }

    /// in-memory 캐시에 넣고 LRU 상한 유지(#H1) — 세션 중 종이 여러 번 바뀌어도 무한 성장 방지.
    private func remember(_ key: String, _ data: Data) {
        mem[key] = data
        touch(key)
        while memOrder.count > memLimit {
            let old = memOrder.removeFirst()
            mem.removeValue(forKey: old)
        }
    }
    /// 접근/삽입 키를 최근(뒤)으로 이동 — 활성 종이 evict 되지 않게 하는 LRU.
    private func touch(_ key: String) {
        if let i = memOrder.firstIndex(of: key) { memOrder.remove(at: i) }
        memOrder.append(key)
    }
}

@MainActor
enum SpriteLoader {
    static let cacheDir: URL = {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PokeTokenBar/sprites")
    }()

    /// 동기 시드와 async 로드가 NSImage 를 공유해 파일 읽기와 이미지 객체 생성을 반복하지 않는다.
    /// 키는 디렉터리를 포함한 파일 경로다. countLimit 은 퇴출 기준이며 엄격한 메모리 상한은 아니다.
    static let imageCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 64
        return cache
    }()

    /// Never evicted, unlike `imageCache`; empty in the app.
    static var pinnedImages: [NSString: NSImage] = [:]

    private static func memoryImage(_ key: NSString) -> NSImage? {
        pinnedImages[key] ?? imageCache.object(forKey: key)
    }

    /// 메모리·디스크 캐시에 이미 있으면 동기 반환(네트워크 없음). 없으면 nil.
    /// shiny 캐시 미스는 일반 캐시로 폴백 — 오프라인에서 live mon 이 알 글리프로 보이는 것 방지.
    /// back 캐시 미스는 앞모습으로 폴백 — 뒷모습이 없어도 화면이 비지 않게.
    static func cachedImage(speciesID: Int, animated: Bool = false, shiny: Bool = false,
                            directory: URL = cacheDir, form: PokemonForm? = nil,
                            back: Bool = false, female: Bool = false) -> NSImage? {
        let ext = animated ? "gif" : "png"
        let key = SpriteStore.cacheKey(speciesID: speciesID, animated: animated, shiny: shiny, form: form,
                                       back: back, female: female)
        let f = directory.appendingPathComponent("\(key).\(ext)")
        let imageKey = f.path as NSString
        if let img = memoryImage(imageKey) { return img }
        if let d = try? Data(contentsOf: f), let img = SpriteFrame.decodeStill(d) {
            imageCache.setObject(img, forKey: imageKey)
            return img
        }
        // 폴백은 일반색 키에만 저장한다 — 나중에 받은 이로치 이미지를 가리지 않게.
        if shiny, let plain = cachedImage(speciesID: speciesID, animated: animated, shiny: false,
                                          directory: directory, form: form, back: back, female: female) {
            return plain
        }
        if back, let front = cachedImage(speciesID: speciesID, animated: animated, shiny: shiny,
                                         directory: directory, form: form, back: false, female: female) {
            return front
        }
        // A female sprite that is not cached yet shows the default one meanwhile.
        guard SpriteStore.usesFemaleSprite(speciesID: speciesID, female: female) else { return nil }
        return cachedImage(speciesID: speciesID, animated: animated, shiny: shiny,
                           directory: directory, form: form, back: back, female: false)
    }

    private final class AnimationFrames {
        let frames: [(image: NSImage, delay: TimeInterval)]
        init(_ frames: [(image: NSImage, delay: TimeInterval)]) { self.frames = frames }
    }
    // Decoded animations are larger than PNGs; keep recent detail visits without retaining the dex.
    private static let animationCache: NSCache<NSString, AnimationFrames> = {
        let cache = NSCache<NSString, AnimationFrames>()
        cache.countLimit = 16
        return cache
    }()

    /// First render and playback share the exact GIF pixels, including its canvas and delays.
    /// A missing back GIF returns [] — callers keep the front fallback until it loads.
    static func cachedFrames(speciesID: Int, shiny: Bool, directory: URL = cacheDir, form: PokemonForm? = nil,
                             back: Bool = false, female: Bool = false) -> [(image: NSImage, delay: TimeInterval)] {
        let key = SpriteStore.cacheKey(speciesID: speciesID, animated: true, shiny: shiny, form: form,
                                       back: back, female: female)
        let file = directory.appendingPathComponent("\(key).gif")
        if let cached = animationCache.object(forKey: file.path as NSString) { return cached.frames }
        guard let data = try? Data(contentsOf: file) else { return [] }
        return rememberFrames(data, file: file)
    }

    private static func rememberFrames(_ data: Data, file: URL) -> [(image: NSImage, delay: TimeInterval)] {
        let frames = GIFDecoder.frames(from: data)
        if !frames.isEmpty { animationCache.setObject(AnimationFrames(frames), forKey: file.path as NSString) }
        return frames
    }

    /// With `back`, the back GIF is tried first (shiny, then plain) and the front GIF is the fallback.
    /// A female individual tries its female GIFs first; the default ones are the fallback.
    static func animationFrames(speciesID: Int, shiny: Bool, store: SpriteStore = .shared,
                                form: PokemonForm? = nil, back: Bool = false, female: Bool = false) async
        -> [(image: NSImage, delay: TimeInterval)] {
        let wantsFemale = SpriteStore.usesFemaleSprite(speciesID: speciesID, female: female)
        var femaleFailedTransiently = false
        for sex in wantsFemale ? [true, false] : [false] {
            // Like a back failure, a transient female failure returns [] so the retry loop asks again
            // instead of settling on the default sprite. Only a 404 falls through.
            if !sex, femaleFailedTransiently { return [] }
            var backFailedTransiently = false
            for facing in back ? [true, false] : [false] {
                // A transient back failure returns [] so the caller's retry loop tries the back GIF again,
                // rather than settling on the front GIF. Only a 404 (no such back sprite) falls through.
                if !facing, backFailedTransiently { return [] }
                for variant in shiny ? [true, false] : [false] {
                    guard !Task.isCancelled else { return [] }
                    let cached = cachedFrames(speciesID: speciesID, shiny: variant,
                                              directory: store.directory, form: form, back: facing, female: sex)
                    if !cached.isEmpty { return cached }
                    guard let data = await store.data(speciesID: speciesID, animated: true,
                                                     shiny: variant, form: form, back: facing, female: sex) else {
                        if facing, !(await store.isConfirmedMissing(speciesID: speciesID, animated: true,
                                                                    shiny: variant, form: form, back: true,
                                                                    female: sex)) {
                            backFailedTransiently = true
                        }
                        if sex, !(await store.isConfirmedMissing(speciesID: speciesID, animated: true,
                                                                 shiny: variant, form: form, back: facing,
                                                                 female: true)) {
                            femaleFailedTransiently = true
                        }
                        continue
                    }
                    let key = SpriteStore.cacheKey(speciesID: speciesID, animated: true,
                                                    shiny: variant, form: form, back: facing, female: sex)
                    let frames = rememberFrames(data, file: store.directory.appendingPathComponent("\(key).gif"))
                    if !frames.isEmpty { return frames }
                }
            }
        }
        return []
    }

    /// Keep the caller's static fallback visible while a transient GIF failure recovers.
    /// The caller owns this await: cancelling its view/load task also cancels requests and backoff.
    static let retryBackoff: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    static func recoveringAnimationFrames(
        speciesID: Int, shiny: Bool, store: SpriteStore = .shared, form: PokemonForm? = nil,
        back: Bool = false, female: Bool = false,
        waitBeforeRetry: (Duration) async throws -> Void = retryBackoff,
        onUnavailable: () async -> Void
    ) async -> [(image: NSImage, delay: TimeInterval)] {
        guard !Task.isCancelled else { return [] }
        // Unsupported species have no GIF endpoint; a static fallback is their final state.
        guard PokemonAssets.hasAnimatedSprite(speciesID: speciesID, form: form, female: female) else {
            await onUnavailable()
            return []
        }
        var retryDelay = Duration.seconds(2)
        var showedFallback = false
        while !Task.isCancelled {
            let frames = await animationFrames(speciesID: speciesID, shiny: shiny, store: store,
                                               form: form, back: back, female: female)
            guard !Task.isCancelled else { return [] }
            if frames.count > 1 { return frames }
            if !showedFallback {
                await onUnavailable()
                showedFallback = true
            }
            guard !Task.isCancelled else { return [] }
            do { try await waitBeforeRetry(retryDelay) } catch { return [] }
            // No attempt limit: cap request frequency during a long outage while keeping recovery
            // within 30 seconds of the next successful request (plus download time).
            retryDelay = min(retryDelay * 2, .seconds(30))
        }
        return []
    }

    /// 정적 스프라이트. animated=true 면 Gen-V 움직이는 스프라이트(없으면 정적으로 폴백).
    /// shiny=true 는 색이 다른 스프라이트 — 미제공 종이면 일반으로 폴백.
    /// back=true 는 뒷모습을 먼저 시도하고, 없으면 앞모습으로 폴백한다.
    static func image(speciesID: Int, animated: Bool = false, shiny: Bool = false,
                      store: SpriteStore = .shared, form: PokemonForm? = nil, back: Bool = false,
                      female: Bool = false) async -> NSImage? {
        for moving in animated ? [true, false] : [false] {
            let key = SpriteStore.cacheKey(speciesID: speciesID, animated: moving, shiny: shiny, form: form,
                                           back: back, female: female)
            let ext = moving ? "gif" : "png"
            let imageKey = store.directory.appendingPathComponent("\(key).\(ext)").path as NSString
            if let img = memoryImage(imageKey) { return img }
            guard let d = await store.data(speciesID: speciesID, animated: moving,
                                          shiny: shiny, form: form, back: back, female: female) else { continue }
            // await 중 같은 종의 다른 행이 로드를 끝냈으면 그 객체를 재사용한다.
            if let img = memoryImage(imageKey) { return img }
            guard let img = SpriteFrame.decodeStill(d) else { continue }
            imageCache.setObject(img, forKey: imageKey)
            return img
        }
        // shiny 미제공 → 일반 폴백, 그다음 back 미제공 → 앞모습 폴백, 마지막으로 여성 미제공 → 기본 스프라이트
        if shiny, let plain = await image(speciesID: speciesID, animated: animated, shiny: false,
                                          store: store, form: form, back: back, female: female) {
            return plain
        }
        if back, let front = await image(speciesID: speciesID, animated: animated, shiny: shiny, store: store,
                                         form: form, female: female) {
            return front
        }
        guard SpriteStore.usesFemaleSprite(speciesID: speciesID, female: female) else {
            return nil
        }
        return await image(speciesID: speciesID, animated: animated, shiny: shiny, store: store,
                           form: form, back: back)
    }

    /// 아이템 스프라이트 — 메모리·디스크 캐시 동기 조회(없으면 nil). 아이콘 즉시 표시용.
    static func cachedItemImage(name: String, directory: URL = cacheDir) -> NSImage? {
        let f = directory.appendingPathComponent("item-\(name).png")
        let imageKey = f.path as NSString
        if let img = memoryImage(imageKey) { return img }
        if let d = try? Data(contentsOf: f), let img = NSImage(data: d) {
            imageCache.setObject(img, forKey: imageKey)
            return img
        }
        return nil
    }

    /// 아이템 스프라이트 — 런타임 로드(+캐시). 미제공/실패면 nil(뷰가 이모지로 폴백).
    static func itemImage(name: String, store: SpriteStore = .shared) async -> NSImage? {
        let imageKey = store.directory.appendingPathComponent("item-\(name).png").path as NSString
        if let img = memoryImage(imageKey) { return img }
        guard let d = await store.data(itemName: name) else { return nil }
        if let img = memoryImage(imageKey) { return img }
        guard let img = NSImage(data: d) else { return nil }
        imageCache.setObject(img, forKey: imageKey)
        return img
    }

    /// 알 스프라이트는 96×96 캔버스에 실제 알이 28×30(≈29%)만 차지 — 그대로 쓰면 프레임에서 아주 작게
    /// 보인다(🥚 이모지는 여백이 없어 꽉 찼음). 콘텐츠 경계로 1회 크롭해 여백을 제거하고 캐시 →
    /// 상점·홈 등 모든 크기에서 이모지처럼 프레임을 꽉 채운다.
    private static var croppedEgg: NSImage?

    /// 크롭 완료분만 동기 반환(미준비면 nil — 동기 크롭 안 함, 히치 방지). 첫 표시 때만 🥚 폴백 후 eggImage 로 교체.
    static func cachedEggImage() -> NSImage? { croppedEgg }

    /// 알 스프라이트 — 런타임 로드 + 콘텐츠 크롭(최초 1회 메모이즈). 오프라인/실패면 nil(뷰가 🥚 폴백).
    static func eggImage() async -> NSImage? {
        if let c = croppedEgg { return c }
        guard let d = await SpriteStore.shared.eggData(), let img = NSImage(data: d) else { return nil }
        croppedEgg = cropToContent(img)
        return croppedEgg
    }

    /// 비투명(alpha>0) 콘텐츠 경계로 크롭 — 큰 투명 여백 제거. 96×96 1회만 수행(메모이즈).
    private static func cropToContent(_ image: NSImage) -> NSImage {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return image }
        let w = rep.pixelsWide, h = rep.pixelsHigh
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.01 {
                if x < minX { minX = x }; if x > maxX { maxX = x }
                if y < minY { minY = y }; if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return image }
        // 콘텐츠 bbox 를 정사각(긴 변 기준)으로 확장해 중앙 정렬 — 알 콘텐츠는 28×30(세로가 김)이라 그대로
        // 크롭하면 SpriteView 의 size×size 정사각 프레임에서 가로로 늘어나 뚱뚱해진다. 정사각 크롭이면 비율 보존.
        let bw = maxX - minX + 1, bh = maxY - minY + 1
        let side = min(max(bw, bh), min(w, h))
        let sx = max(0, min(minX - (side - bw) / 2, w - side))
        let sy = max(0, min(minY - (side - bh) / 2, h - side))
        guard let cg = rep.cgImage?.cropping(to: CGRect(x: sx, y: sy, width: side, height: side))
        else { return image }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

/// 스프라이트를 정사각 프레임에 넣을 때의 **비율 유지** 기하 — 팝오버(SpriteView)와 메뉴바가 공유한다.
///
/// Gen-V 움직이는 스프라이트(GIF)는 캔버스가 종마다 다르고 정사각이 아니다 — 잭키(#325) 36×66,
/// 피카츄(#25) 50×46, 팬텀(#143) 74×75. 반면 정적 스프라이트는 96×96, 아이템은 30×30 으로 전부
/// 정사각이라 "size×size 로 늘려 채우기"가 정적 경로에서는 아무 증상이 없다가 GIF 경로에서만
/// 왜곡으로 드러났다(잭키 = 가로 1.83배). 두 호출부가 같은 식을 쓰게 여기로 모은다.
enum SpriteFit {
    /// `box`×`box` 정사각 안에 원본 비율을 유지해 맞춘 크기(contentMode .fit — 긴 변이 box 에 닿는다).
    /// 원본 크기가 비었으면(디코드 실패 등) 정사각 폴백 — 0 나눗셈 방지.
    static func size(for pixelSize: CGSize, box: CGFloat) -> CGSize {
        size(for: pixelSize, width: box, height: box)
    }

    /// Empty space kept around a sprite inside its box, as a share of the box on each side. One value for
    /// every surface and source; a sprite stands `margin × box` above the bottom edge of its box.
    static let margin: CGFloat = 0.02

    /// The square a sprite is fit into: its box minus the margin on both sides.
    static func contentBox(_ box: CGFloat) -> CGFloat { box * (1 - 2 * margin) }

    /// An animated crop drawn below this share of its static art's height counts as too small.
    static let wideScaleThreshold: CGFloat = 0.85
    /// A scaled-up animated crop may grow at most this much wider than its fitted width.
    static let wideScaleMaxGrowth: CGFloat = 1.4

    /// The fit of an animated crop in `box`, scaled up toward the static art's drawn height when its
    /// width-limited pose leaves it much smaller. Never shrinks; without a usable reference it is the plain fit.
    /// `body` is the Pokémon's horizontal extent as fractions of the crop's width (`SpriteBody.span`); the image is
    /// drawn shifted by `bodyOffset` so that span is centered, and the growth stops where its width fills the box.
    static func animatedSize(for animated: CGSize, reference: CGSize?, box: CGFloat,
                             body: ClosedRange<CGFloat>? = nil) -> CGSize {
        let fit = size(for: animated, box: box)
        guard let reference, reference.width > 0, reference.height > 0,
              animated.width > 0, animated.height > 0 else { return fit }
        let target = size(for: reference, box: box).height
        guard fit.height < target * wideScaleThreshold else { return fit }
        var scale = min(target / fit.height, wideScaleMaxGrowth)
        if let body {
            let bodyWidth = (body.upperBound - body.lowerBound) * fit.width
            if bodyWidth > 0 { scale = min(scale, max(1, box / bodyWidth)) }
        }
        return CGSize(width: fit.width * scale, height: fit.height * scale)
    }

    /// Horizontal shift (pt, right positive) of an image drawn at `drawn` size that puts its `body` span in the
    /// middle of the slot. Zero without a span.
    static func bodyOffset(drawn: CGSize, body: ClosedRange<CGFloat>?) -> CGFloat {
        guard let body else { return 0 }
        return (0.5 - (body.lowerBound + body.upperBound) / 2) * drawn.width
    }

    /// Same fit inside a `width`×`height` box. An empty source falls back to a square on the shorter side.
    static func size(for pixelSize: CGSize, width: CGFloat, height: CGFloat) -> CGSize {
        guard pixelSize.width > 0, pixelSize.height > 0 else {
            let side = min(width, height)
            return CGSize(width: side, height: side)
        }
        let scale = min(width / pixelSize.width, height / pixelSize.height)
        return CGSize(width: pixelSize.width * scale, height: pixelSize.height * scale)
    }
}

/// The Pokémon's horizontal extent in an animation, apart from effects that flare out for a few frames.
enum SpriteBody {
    private final class Span {
        let range: ClosedRange<CGFloat>?
        init(_ range: ClosedRange<CGFloat>?) { self.range = range }
    }
    nonisolated(unsafe) private static let cache = NSCache<NSImage, Span>()

    /// Median left and right edge of the frames' opaque pixels, as fractions of the image width. Bubbles or
    /// sparks that reach the canvas edge in a minority of frames do not move the median. Cached by first frame.
    static func span(first: NSImage, of frames: () -> [NSImage]) -> ClosedRange<CGFloat>? {
        if let cached = cache.object(forKey: first) { return cached.range }
        let frames = frames()
        guard frames.count > 1 else { return nil }
        var lefts: [CGFloat] = [], rights: [CGFloat] = []
        for frame in frames {
            var rect = CGRect(origin: .zero, size: frame.size)
            guard let cg = frame.cgImage(forProposedRect: &rect, context: nil, hints: nil),
                  let box = SpriteFrame.opaqueBounds(of: cg) else { continue }
            lefts.append(box.minX / CGFloat(cg.width))
            rights.append(box.maxX / CGFloat(cg.width))
        }
        let range = lefts.isEmpty ? nil : lefts.sorted()[lefts.count / 2]...rights.sorted()[rights.count / 2]
        cache.setObject(Span(range), forKey: first)
        return range
    }
}

/// Where a sprite's visible top sits inside its square box, so overlays can hug the Pokémon
/// instead of the (often emptier) box. Most Gen-V canvases do not fill the box.
enum SpriteVisibleTop {
    private static let alphaThreshold: UInt8 = 16
    /// The bubble's tail points at the horizontal center, so only this middle band of the image
    /// decides the anchor. Raised arms, ears and tails at the sides must not.
    private static let centralBand: ClosedRange<Double> = 0.35...0.65
    /// Opaque-row scan results, per decoded image. Frames and the egg are decoded once, then reused.
    nonisolated(unsafe) private static let cache = NSCache<NSImage, NSNumber>()

    /// Distance (pt) from the box top to the first visible row of an image that is aspect-fit
    /// and bottom-anchored in a `box`×`box` slot (`SpriteView.fitted`). `opaqueTopFraction` is the
    /// share of the image height above its first opaque row (0 = the sprite touches the image top).
    static func inset(box: CGFloat, imageSize: CGSize, opaqueTopFraction: CGFloat,
                      reference: CGSize? = nil, body: ClosedRange<CGFloat>? = nil) -> CGFloat {
        let fit = SpriteFit.animatedSize(for: imageSize, reference: reference, box: SpriteFit.contentBox(box),
                                         body: body)
        return box - SpriteFit.margin * box - fit.height + min(max(opaqueTopFraction, 0), 1) * fit.height
    }

    /// Which top to anchor to across an animation: the median frame. The minimum would follow the few
    /// frames that jump or stretch to the canvas top (Rotom-Heat: min 0, typical 0.3), dragging the
    /// bubble far above the sprite. The sprite may still rise into the bubble on frames above the
    /// median; the bubble is drawn over it.
    static func anchorFraction(of frameFractions: [CGFloat]) -> CGFloat {
        guard !frameFractions.isEmpty else { return 0 }
        return frameFractions.sorted()[frameFractions.count / 2]
    }

    /// Y of a bubble's top edge, measured from the box top, so its tail tip lands `overlap` pt
    /// below the sprite's visible top. Rounded to whole points: a pixel-art bubble drawn at a
    /// fractional offset leaves seams and blurred edges.
    static func bubbleTopOffset(visibleTop: CGFloat, bubbleHeight: CGFloat, overlap: CGFloat) -> CGFloat {
        (visibleTop + overlap - bubbleHeight).rounded()
    }

    /// Share of the image height above the first non-transparent row of the central band
    /// (the whole width when the band is empty); 0 when the image cannot be read.
    /// `center` is the share of the width the band sits on: 0.5, or the body's center for an animation drawn
    /// body-centered (one value per animation, so the per-image cache stays valid).
    static func opaqueTopFraction(of image: NSImage, center: CGFloat = 0.5) -> CGFloat {
        if let cached = cache.object(forKey: image) { return CGFloat(cached.doubleValue) }
        let fraction = scanOpaqueTopFraction(of: image, center: center)
        cache.setObject(NSNumber(value: Double(fraction)), forKey: image)
        return fraction
    }

    private static func scanOpaqueTopFraction(of image: NSImage, center: CGFloat) -> CGFloat {
        var rect = CGRect(origin: .zero, size: image.size)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil),
              cg.width > 0, cg.height > 0,
              let context = CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8,
                                      bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data
        else { return 0 }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: cg.width * cg.height * 4)
        let shift = Double(center) - 0.5
        let bandStart = max(0, Int(Double(cg.width) * (centralBand.lowerBound + shift)))
        let bandEnd = max(bandStart + 1, Int(Double(cg.width) * (centralBand.upperBound + shift)))
        // Memory row 0 is the top row of the drawn image.
        func firstOpaqueRow(columns: Range<Int>) -> Int? {
            for row in 0..<cg.height {
                for column in columns where pixels[(row * cg.width + column) * 4 + 3] > alphaThreshold {
                    return row
                }
            }
            return nil
        }
        let row = firstOpaqueRow(columns: bandStart..<min(bandEnd, cg.width)) ?? firstOpaqueRow(columns: 0..<cg.width)
        return row.map { CGFloat($0) / CGFloat(cg.height) } ?? 0
    }
}
