/// What an exercise is done with. Raw values are the contract's JSON values.
public enum Equipment: String, Codable, CaseIterable, Sendable {
    case barbell
    case dumbbell
    case machine
    case cable
    case smithMachine = "smith_machine"
    case bodyweight
    case kettlebell
    case band
    case other
}
