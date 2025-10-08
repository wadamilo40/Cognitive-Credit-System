(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-ALREADY-EXISTS (err u104))
(define-constant ERR-INSUFFICIENT-CREDITS (err u105))
(define-constant ERR-ASSESSMENT-EXPIRED (err u106))
(define-constant ERR-SKILL-NOT-VERIFIED (err u107))
(define-constant ERR-INVALID-SCORE (err u108))
(define-constant ERR-COOLDOWN-ACTIVE (err u109))
(define-constant ERR-MINIMUM-NOT-MET (err u110))

(define-data-var next-user-id uint u0)
(define-data-var next-assessment-id uint u0)
(define-data-var next-skill-id uint u0)
(define-data-var base-credit-amount uint u100)
(define-data-var max-credit-limit uint u10000)
(define-data-var assessment-duration uint u2160)
(define-data-var skill-verification-minimum uint u75)

(define-map user-profiles
    { user-id: uint }
    {
        wallet: principal,
        display-name: (string-ascii 40),
        credit-balance: uint,
        total-assessments: uint,
        verified-skills: uint,
        learning-streak: uint,
        performance-level: uint,
        cognitive-tier: (string-ascii 15),
        last-active: uint,
        reputation: uint,
        expertise-area: (string-ascii 80)
    }
)

(define-map cognitive-assessments
    { assessment-id: uint }
    {
        user-id: uint,
        skill-category: (string-ascii 40),
        test-type: (string-ascii 25),
        points-earned: uint,
        max-points: uint,
        difficulty: uint,
        time-taken: uint,
        test-date: uint,
        expires-at: uint,
        is-verified: bool,
        verifier: (optional principal)
    }
)

(define-map skill-definitions
    { skill-id: uint }
    {
        skill-name: (string-ascii 50),
        category: (string-ascii 30),
        difficulty-level: uint,
        requires-verification: bool,
        credit-multiplier: uint,
        total-tests: uint,
        average-score: uint,
        description: (string-ascii 150)
    }
)

(define-map user-skill-progress
    { user-id: uint, skill-id: uint }
    {
        skill-level: uint,
        highest-score: uint,
        test-count: uint,
        last-tested: uint,
        verified-status: uint,
        improvement-trend: uint,
        study-hours: uint
    }
)

(define-map achievement-records
    { user-id: uint, achievement-id: uint }
    {
        achievement-name: (string-ascii 35),
        milestone-value: uint,
        credit-bonus: uint,
        earned-date: uint,
        description: (string-ascii 120),
        rarity: (string-ascii 15)
    }
)

(define-map credit-history
    { transaction-id: uint }
    {
        user-id: uint,
        transaction-type: (string-ascii 25),
        credit-amount: int,
        description: (string-ascii 80),
        timestamp: uint,
        related-assessment: (optional uint),
        approved-by: (optional principal)
    }
)

(define-map performance-analytics
    { user-id: uint, period: uint }
    {
        tests-completed: uint,
        average-score: uint,
        skill-growth: uint,
        consistency-rating: uint,
        learning-speed: uint,
        cognitive-improvement: uint
    }
)

(define-data-var next-transaction-id uint u0)
(define-data-var next-achievement-id uint u0)

(define-private (compute-credit-score (base uint) (performance uint) (bonus uint))
    (let ((total (+ base (* performance u3) bonus)))
        (if (> total (var-get max-credit-limit))
            (var-get max-credit-limit)
            total
        )
    )
)

(define-private (determine-cognitive-tier (credits uint))
    (if (>= credits u8000)
        "Master"
        (if (>= credits u5000)
            "Expert"
            (if (>= credits u2500)
                "Advanced"
                (if (>= credits u1000)
                    "Intermediate"
                    "Novice"
                )
            )
        )
    )
)

(define-private (calculate-performance (score uint) (max-score uint))
    (if (> max-score u0)
        (/ (* score u100) max-score)
        u0
    )
)

(define-private (is-assessment-current (assessment-id uint))
    (let ((assessment (unwrap! (map-get? cognitive-assessments { assessment-id: assessment-id }) false)))
        (> (get expires-at assessment) stacks-block-height)
    )
)

(define-private (update-user-credits (user-id uint) (performance uint) (verified bool))
    (let ((user (unwrap! (map-get? user-profiles { user-id: user-id }) false)))
        (let (
            (verification-bonus (if verified u150 u0))
            (new-credits (compute-credit-score (get credit-balance user) performance verification-bonus))
            (new-tier (determine-cognitive-tier new-credits))
        )
            (map-set user-profiles
                { user-id: user-id }
                (merge user {
                    credit-balance: new-credits,
                    cognitive-tier: new-tier,
                    performance-level: (+ (get performance-level user) performance),
                    last-active: stacks-block-height
                })
            )
            (let ((tx-id (var-get next-transaction-id)))
                (var-set next-transaction-id (+ tx-id u1))
                (map-set credit-history
                    { transaction-id: tx-id }
                    {
                        user-id: user-id,
                        transaction-type: "assessment-reward",
                        credit-amount: (to-int (- new-credits (get credit-balance user))),
                        description: "Cognitive assessment completion",
                        timestamp: stacks-block-height,
                        related-assessment: none,
                        approved-by: (some tx-sender)
                    }
                )
            )
        )
    )
)

(define-public (create-user-profile (display-name (string-ascii 40)) (expertise-area (string-ascii 80)))
    (let ((user-id (var-get next-user-id)))
        (asserts! (> (len display-name) u0) ERR-INVALID-INPUT)
        (var-set next-user-id (+ user-id u1))
        (map-set user-profiles
            { user-id: user-id }
            {
                wallet: tx-sender,
                display-name: display-name,
                credit-balance: (var-get base-credit-amount),
                total-assessments: u0,
                verified-skills: u0,
                learning-streak: u0,
                performance-level: u0,
                cognitive-tier: "Novice",
                last-active: stacks-block-height,
                reputation: u50,
                expertise-area: expertise-area
            }
        )
        (ok user-id)
    )
)

(define-public (define-skill-category (skill-name (string-ascii 50)) (category (string-ascii 30)) (difficulty uint) (multiplier uint) (description (string-ascii 150)))
    (let ((skill-id (var-get next-skill-id)))
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (and (> difficulty u0) (<= difficulty u10)) ERR-INVALID-INPUT)
        (asserts! (and (> multiplier u0) (<= multiplier u10)) ERR-INVALID-INPUT)
        (var-set next-skill-id (+ skill-id u1))
        (map-set skill-definitions
            { skill-id: skill-id }
            {
                skill-name: skill-name,
                category: category,
                difficulty-level: difficulty,
                requires-verification: (>= difficulty u6),
                credit-multiplier: multiplier,
                total-tests: u0,
                average-score: u0,
                description: description
            }
        )
        (ok skill-id)
    )
)

(define-public (take-assessment (user-id uint) (skill-id uint) (test-type (string-ascii 25)) (points-earned uint) (max-points uint) (time-taken uint))
    (let (
        (user (unwrap! (map-get? user-profiles { user-id: user-id }) ERR-NOT-FOUND))
        (skill (unwrap! (map-get? skill-definitions { skill-id: skill-id }) ERR-NOT-FOUND))
        (assessment-id (var-get next-assessment-id))
    )
        (asserts! (is-eq tx-sender (get wallet user)) ERR-UNAUTHORIZED)
        (asserts! (and (> points-earned u0) (<= points-earned max-points)) ERR-INVALID-SCORE)
        (asserts! (> time-taken u0) ERR-INVALID-INPUT)
        
        (var-set next-assessment-id (+ assessment-id u1))
        (map-set cognitive-assessments
            { assessment-id: assessment-id }
            {
                user-id: user-id,
                skill-category: (get category skill),
                test-type: test-type,
                points-earned: points-earned,
                max-points: max-points,
                difficulty: (get difficulty-level skill),
                time-taken: time-taken,
                test-date: stacks-block-height,
                expires-at: (+ stacks-block-height (var-get assessment-duration)),
                is-verified: false,
                verifier: none
            }
        )
        
        (let ((performance (calculate-performance points-earned max-points)))
            (update-user-credits user-id performance false)
            (map-set user-profiles
                { user-id: user-id }
                (merge user {
                    total-assessments: (+ (get total-assessments user) u1),
                    learning-streak: (+ (get learning-streak user) u1)
                })
            )
            
            (let ((current-progress (default-to
                    { skill-level: u0, highest-score: u0, test-count: u0, last-tested: u0, verified-status: u0, improvement-trend: u0, study-hours: u0 }
                    (map-get? user-skill-progress { user-id: user-id, skill-id: skill-id })
                )))
                (map-set user-skill-progress
                    { user-id: user-id, skill-id: skill-id }
                    (merge current-progress {
                        skill-level: performance,
                        highest-score: (if (> points-earned (get highest-score current-progress)) points-earned (get highest-score current-progress)),
                        test-count: (+ (get test-count current-progress) u1),
                        last-tested: stacks-block-height,
                        study-hours: (+ (get study-hours current-progress) (/ time-taken u60))
                    })
                )
            )
        )
        (ok assessment-id)
    )
)

(define-public (verify-assessment (assessment-id uint) (verified bool))
    (let ((assessment (unwrap! (map-get? cognitive-assessments { assessment-id: assessment-id }) ERR-NOT-FOUND)))
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (is-assessment-current assessment-id) ERR-ASSESSMENT-EXPIRED)
        
        (map-set cognitive-assessments
            { assessment-id: assessment-id }
            (merge assessment {
                is-verified: verified,
                verifier: (some tx-sender)
            })
        )
        
        (if verified
            (let (
                (user-id (get user-id assessment))
                (performance (calculate-performance (get points-earned assessment) (get max-points assessment)))
            )
                (update-user-credits user-id performance true)
                (let ((user (unwrap-panic (map-get? user-profiles { user-id: user-id }))))
                    (map-set user-profiles
                        { user-id: user-id }
                        (merge user { verified-skills: (+ (get verified-skills user) u1) })
                    )
                )
            )
            true
        )
        (ok verified)
    )
)

(define-public (grant-achievement (user-id uint) (achievement-name (string-ascii 35)) (milestone uint) (credit-bonus uint) (description (string-ascii 120)))
    (let (
        (user (unwrap! (map-get? user-profiles { user-id: user-id }) ERR-NOT-FOUND))
        (achievement-id (var-get next-achievement-id))
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (> credit-bonus u0) ERR-INVALID-INPUT)
        
        (var-set next-achievement-id (+ achievement-id u1))
        (map-set achievement-records
            { user-id: user-id, achievement-id: achievement-id }
            {
                achievement-name: achievement-name,
                milestone-value: milestone,
                credit-bonus: credit-bonus,
                earned-date: stacks-block-height,
                description: description,
                rarity: (if (>= credit-bonus u500) "Legendary" (if (>= credit-bonus u200) "Rare" "Common"))
            }
        )
        
        (let ((new-balance (+ (get credit-balance user) credit-bonus)))
            (map-set user-profiles
                { user-id: user-id }
                (merge user {
                    credit-balance: (if (> new-balance (var-get max-credit-limit)) (var-get max-credit-limit) new-balance),
                    reputation: (+ (get reputation user) credit-bonus)
                })
            )
        )
        
        (let ((tx-id (var-get next-transaction-id)))
            (var-set next-transaction-id (+ tx-id u1))
            (map-set credit-history
                { transaction-id: tx-id }
                {
                    user-id: user-id,
                    transaction-type: "achievement-bonus",
                    credit-amount: (to-int credit-bonus),
                    description: achievement-name,
                    timestamp: stacks-block-height,
                    related-assessment: none,
                    approved-by: (some tx-sender)
                }
            )
        )
        (ok achievement-id)
    )
)

(define-public (transfer-credits (from-user uint) (to-user uint) (amount uint))
    (let (
        (sender-profile (unwrap! (map-get? user-profiles { user-id: from-user }) ERR-NOT-FOUND))
        (receiver-profile (unwrap! (map-get? user-profiles { user-id: to-user }) ERR-NOT-FOUND))
    )
        (asserts! (is-eq tx-sender (get wallet sender-profile)) ERR-UNAUTHORIZED)
        (asserts! (>= (get credit-balance sender-profile) amount) ERR-INSUFFICIENT-CREDITS)
        (asserts! (> amount u0) ERR-INVALID-INPUT)
        
        (map-set user-profiles
            { user-id: from-user }
            (merge sender-profile { credit-balance: (- (get credit-balance sender-profile) amount) })
        )
        
        (let ((new-receiver-balance (+ (get credit-balance receiver-profile) amount)))
            (map-set user-profiles
                { user-id: to-user }
                (merge receiver-profile {
                    credit-balance: (if (> new-receiver-balance (var-get max-credit-limit)) (var-get max-credit-limit) new-receiver-balance)
                })
            )
        )
        
        (let ((tx-id-out (var-get next-transaction-id)))
            (var-set next-transaction-id (+ tx-id-out u1))
            (map-set credit-history
                { transaction-id: tx-id-out }
                {
                    user-id: from-user,
                    transaction-type: "transfer-out",
                    credit-amount: (- 0 (to-int amount)),
                    description: "Credit transfer sent",
                    timestamp: stacks-block-height,
                    related-assessment: none,
                    approved-by: (some tx-sender)
                }
            )
            (let ((tx-id-in (var-get next-transaction-id)))
                (var-set next-transaction-id (+ tx-id-in u1))
                (map-set credit-history
                    { transaction-id: tx-id-in }
                    {
                        user-id: to-user,
                        transaction-type: "transfer-in",
                        credit-amount: (to-int amount),
                        description: "Credit transfer received",
                        timestamp: stacks-block-height,
                        related-assessment: none,
                        approved-by: (some tx-sender)
                    }
                )
            )
        )
        (ok true)
    )
)

(define-public (update-performance-data (user-id uint) (period uint))
    (let (
        (user (unwrap! (map-get? user-profiles { user-id: user-id }) ERR-NOT-FOUND))
        (current-metrics (default-to
            { tests-completed: u0, average-score: u0, skill-growth: u0, consistency-rating: u0, learning-speed: u0, cognitive-improvement: u0 }
            (map-get? performance-analytics { user-id: user-id, period: period })
        ))
    )
        (asserts! (is-eq tx-sender (get wallet user)) ERR-UNAUTHORIZED)
        
        (map-set performance-analytics
            { user-id: user-id, period: period }
            (merge current-metrics {
                tests-completed: (get total-assessments user),
                average-score: (get performance-level user),
                skill-growth: (get verified-skills user),
                consistency-rating: (get learning-streak user),
                learning-speed: (/ (get total-assessments user) (if (> (- stacks-block-height (get last-active user)) u1) (- stacks-block-height (get last-active user)) u1)),
                cognitive-improvement: (if (> (get credit-balance user) (var-get base-credit-amount))
                                        (- (get credit-balance user) (var-get base-credit-amount))
                                        u0)
            })
        )
        (ok true)
    )
)

(define-public (redeem-credits (user-id uint) (amount uint))
    (let ((user (unwrap! (map-get? user-profiles { user-id: user-id }) ERR-NOT-FOUND)))
        (asserts! (is-eq tx-sender (get wallet user)) ERR-UNAUTHORIZED)
        (asserts! (>= (get credit-balance user) amount) ERR-INSUFFICIENT-CREDITS)
        (asserts! (>= amount u50) ERR-MINIMUM-NOT-MET)
        
        (map-set user-profiles
            { user-id: user-id }
            (merge user { credit-balance: (- (get credit-balance user) amount) })
        )
        
        (let ((tx-id (var-get next-transaction-id)))
            (var-set next-transaction-id (+ tx-id u1))
            (map-set credit-history
                { transaction-id: tx-id }
                {
                    user-id: user-id,
                    transaction-type: "redemption",
                    credit-amount: (- 0 (to-int amount)),
                    description: "Credit redemption",
                    timestamp: stacks-block-height,
                    related-assessment: none,
                    approved-by: (some tx-sender)
                }
            )
        )
        (ok amount)
    )
)

(define-public (update-system-config (base-credits uint) (max-credits uint) (assessment-duration-new uint) (verification-min uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (> max-credits base-credits) ERR-INVALID-INPUT)
        (asserts! (and (>= verification-min u50) (<= verification-min u100)) ERR-INVALID-INPUT)
        (var-set base-credit-amount base-credits)
        (var-set max-credit-limit max-credits)
        (var-set assessment-duration assessment-duration-new)
        (var-set skill-verification-minimum verification-min)
        (ok true)
    )
)

(define-read-only (get-user-profile (user-id uint))
    (map-get? user-profiles { user-id: user-id })
)

(define-read-only (get-assessment (assessment-id uint))
    (map-get? cognitive-assessments { assessment-id: assessment-id })
)

(define-read-only (get-skill-definition (skill-id uint))
    (map-get? skill-definitions { skill-id: skill-id })
)

(define-read-only (get-user-skill-data (user-id uint) (skill-id uint))
    (map-get? user-skill-progress { user-id: user-id, skill-id: skill-id })
)

(define-read-only (get-achievement (user-id uint) (achievement-id uint))
    (map-get? achievement-records { user-id: user-id, achievement-id: achievement-id })
)

(define-read-only (get-credit-record (transaction-id uint))
    (map-get? credit-history { transaction-id: transaction-id })
)

(define-read-only (get-performance-data (user-id uint) (period uint))
    (map-get? performance-analytics { user-id: user-id, period: period })
)

(define-read-only (get-system-info)
    {
        total-users: (var-get next-user-id),
        total-assessments: (var-get next-assessment-id),
        total-skills: (var-get next-skill-id),
        base-credit-amount: (var-get base-credit-amount),
        max-credit-limit: (var-get max-credit-limit),
        assessment-duration: (var-get assessment-duration),
        verification-minimum: (var-get skill-verification-minimum)
    }
)

(define-read-only (can-transfer-credits (user-id uint) (amount uint))
    (let ((user (map-get? user-profiles { user-id: user-id })))
        (and
            (is-some user)
            (>= (get credit-balance (unwrap-panic user)) amount)
            (> amount u0)
        )
    )
)