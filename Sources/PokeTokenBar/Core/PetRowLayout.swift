import CoreGraphics

/// Where the friends stand around the main pet on the floating panel. Pure geometry, so the saved home
/// (the main pet's origin) survives friends coming and going.
struct PetRowLayout: Equatable {
    static let friendScale: CGFloat = 0.55
    /// How far a friend's box reaches into its neighbour's, as a share of the friend's size.
    static let friendOverlapScale: CGFloat = 0.28

    let friendCount: Int
    /// Friends `0..<leftCount` stand left of the main pet, the rest right; on each side the lower index stands nearer.
    let leftCount: Int

    /// `leftCount` defaults to every friend on the left.
    init(friendCount: Int = 0, leftCount: Int? = nil) {
        self.friendCount = max(0, friendCount)
        self.leftCount = min(self.friendCount, max(0, leftCount ?? friendCount))
    }

    static let single = PetRowLayout()

    var rightCount: Int { friendCount - leftCount }

    static func friendSize(petSize: CGFloat) -> CGFloat { (petSize * friendScale).rounded() }

    static func friendOverlap(petSize: CGFloat) -> CGFloat { (friendSize(petSize: petSize) * friendOverlapScale).rounded() }

    static func friendSlotWidth(petSize: CGFloat) -> CGFloat { friendSize(petSize: petSize) - friendOverlap(petSize: petSize) }

    /// How many friends stand left: an even split, the extra one on the left, shifted only as far as the room on
    /// each side (in friend slots) needs.
    static func leftCount(friendCount: Int, leftRoom: Int, rightRoom: Int) -> Int {
        let preferred = min((friendCount + 1) / 2, max(0, leftRoom))
        return min(friendCount, max(preferred, friendCount - max(0, rightRoom)))
    }

    func friendsWidth(petSize: CGFloat) -> CGFloat {
        CGFloat(friendCount) * Self.friendSlotWidth(petSize: petSize)
    }

    /// Friend room on the main pet's left and right.
    func friendMargins(petSize: CGFloat) -> (left: CGFloat, right: CGFloat) {
        let slot = Self.friendSlotWidth(petSize: petSize)
        return (CGFloat(leftCount) * slot, CGFloat(rightCount) * slot)
    }

    /// Room the bubble needs on each side of the main pet.
    private func bubbleSide(petSize: CGFloat, bubbleWidth: CGFloat) -> CGFloat {
        max(0, (bubbleWidth - petSize) / 2)
    }

    /// Space left and right of the main pet. Friends fill the margin next to it, so a bubble does not move them.
    func margins(petSize: CGFloat, bubbleWidth: CGFloat?) -> (left: CGFloat, right: CGFloat) {
        let side = bubbleWidth.map { bubbleSide(petSize: petSize, bubbleWidth: $0) } ?? 0
        let friends = friendMargins(petSize: petSize)
        return (max(friends.left, side), max(friends.right, side))
    }

    func panelWidth(petSize: CGFloat, bubbleWidth: CGFloat?) -> CGFloat {
        let m = margins(petSize: petSize, bubbleWidth: bubbleWidth)
        return m.left + petSize + m.right
    }

    /// Distance from the panel's left edge to the main pet.
    func mainXOffset(petSize: CGFloat, bubbleWidth: CGFloat?) -> CGFloat {
        margins(petSize: petSize, bubbleWidth: bubbleWidth).left
    }

    /// Slots left to right: the main pet is slot 0, friend `i` is slot `i + 1`. Two friends split one each side
    /// stand as [1, 0, 2].
    var slotOrder: [Int] {
        let left = leftCount > 0 ? Array((1...leftCount).reversed()) : []
        let right = rightCount > 0 ? Array((leftCount + 1)...friendCount) : []
        return left + [0] + right
    }

    func isOnRight(slot: Int) -> Bool { slot > leftCount }

    enum Hit: Equatable { case main, friend(Int) }

    /// Which pet a click at `x` (panel coordinates) lands on. Clicks on the margin around the main pet count as the main pet.
    func hit(x: CGFloat, petSize: CGFloat, bubbleWidth: CGFloat?) -> Hit {
        guard friendCount > 0 else { return .main }
        let mainX = mainXOffset(petSize: petSize, bubbleWidth: bubbleWidth)
        let slot = Self.friendSlotWidth(petSize: petSize)
        if x < mainX {
            let index = Int((mainX - x) / slot)
            return index < leftCount ? .friend(index) : .main
        }
        let distance = x - (mainX + petSize)
        guard distance > 0 else { return .main }
        let index = Int(distance / slot)
        return index < rightCount ? .friend(leftCount + index) : .main
    }
}
