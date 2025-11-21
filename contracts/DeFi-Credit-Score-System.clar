(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-SCORE (err u101))
(define-constant ERR-USER-NOT-FOUND (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-LOAN-NOT-FOUND (err u104))
(define-constant ERR-LOAN-ALREADY-REPAID (err u105))
(define-constant ERR-INSUFFICIENT-SCORE (err u106))
(define-constant ERR-HISTORY-NOT-FOUND (err u107))
(define-constant ERR-INSUFFICIENT-COLLATERAL (err u108))
(define-constant ERR-COLLATERAL-NOT-FOUND (err u109))
(define-constant ERR-LOAN-NOT-LIQUIDATABLE (err u110))
(define-constant ERR-TRANSFER-FAILED (err u111))
(define-constant ERR-INSUFFICIENT-DATA (err u112))
(define-constant ERR-INVALID-PERIOD (err u113))
(define-constant ERR-PORTFOLIO-NOT-FOUND (err u114))
(define-constant ERR-ANALYTICS-UPDATE-FAILED (err u115))

(define-constant ADMIN-ADDRESS 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
(define-constant MIN-CREDIT-SCORE u300)
(define-constant MAX-CREDIT-SCORE u850)
(define-constant INITIAL-CREDIT-SCORE u500)
(define-constant SCORE-INCREMENT u10)
(define-constant SCORE-DECREMENT u20)
(define-constant COLLATERAL-RATIO u150)
(define-constant LIQUIDATION-THRESHOLD u120)
(define-constant LIQUIDATION-PENALTY u10)

;; Analytics Constants
(define-constant ROLLING-7DAY u7)
(define-constant ROLLING-30DAY u30)
(define-constant ROLLING-90DAY u90)
(define-constant LOW-RISK-THRESHOLD u700)
(define-constant MEDIUM-RISK-THRESHOLD u500)
(define-constant HIGH-RISK-THRESHOLD u350)
(define-constant BASE-INTEREST-RATE u5)
(define-constant RISK-MULTIPLIER u2)
(define-constant VOLATILITY-THRESHOLD u50)
(define-constant PORTFOLIO-HEALTH-EXCELLENT u90)
(define-constant PORTFOLIO-HEALTH-GOOD u70)
(define-constant PORTFOLIO-HEALTH-FAIR u50)

(define-data-var contract-owner principal ADMIN-ADDRESS)

(define-map UserCreditScores
    principal
    {
        score: uint,
        total-loans: uint,
        repaid-loans: uint,
        last-update: uint,
    }
)

(define-map Loans
    uint
    {
        borrower: principal,
        amount: uint,
        due-date: uint,
        repaid: bool,
        repayment-date: (optional uint),
    }
)

(define-data-var loan-counter uint u0)
(define-data-var history-counter uint u0)

(define-map LoanCollateral
    uint
    {
        collateral-amount: uint,
        collateral-type: (string-ascii 10),
        locked: bool,
        liquidated: bool,
    }
)

(define-map CreditHistory
    uint
    {
        user: principal,
        event-type: (string-ascii 20),
        score-before: uint,
        score-after: uint,
        amount: (optional uint),
        loan-id: (optional uint),
        timestamp: uint,
    }
)

(define-map UserLatestHistory
    principal
    uint
)

;; Analytics Data Maps
(define-map CreditScoreTrends
    principal
    {
        rolling-7day: uint,
        rolling-30day: uint,
        rolling-90day: uint,
        volatility-score: uint,
        last-updated: uint,
    }
)

(define-map RiskAssessments
    principal
    {
        risk-tier: (string-ascii 20),
        default-probability: uint,
        risk-adjusted-rate: uint,
        assessment-timestamp: uint,
    }
)

(define-map PortfolioMetrics
    uint
    {
        total-users: uint,
        low-risk-count: uint,
        medium-risk-count: uint,
        high-risk-count: uint,
        critical-risk-count: uint,
        average-score: uint,
        portfolio-health: uint,
        last-updated: uint,
    }
)

(define-data-var portfolio-counter uint u0)

(define-private (min
        (a uint)
        (b uint)
    )
    (if (< a b)
        a
        b
    )
)

(define-private (max
        (a uint)
        (b uint)
    )
    (if (> a b)
        a
        b
    )
)

(define-private (record-credit-event
        (user principal)
        (event-type (string-ascii 20))
        (score-before uint)
        (score-after uint)
        (amount (optional uint))
        (loan-id (optional uint))
    )
    (begin
        (var-set history-counter (+ (var-get history-counter) u1))
        (let ((history-id (var-get history-counter)))
            (map-set CreditHistory history-id {
                user: user,
                event-type: event-type,
                score-before: score-before,
                score-after: score-after,
                amount: amount,
                loan-id: loan-id,
                timestamp: burn-block-height,
            })
            (map-set UserLatestHistory user history-id)
            history-id
        )
    )
)

(define-read-only (get-credit-score (user principal))
    (match (map-get? UserCreditScores user)
        score-data (ok score-data)
        (err ERR-USER-NOT-FOUND)
    )
)

(define-public (initialize-credit-score)
    (let ((caller tx-sender))
        (asserts! (is-none (map-get? UserCreditScores caller))
            (err ERR-INVALID-SCORE)
        )
        (map-set UserCreditScores caller {
            score: INITIAL-CREDIT-SCORE,
            total-loans: u0,
            repaid-loans: u0,
            last-update: burn-block-height,
        })
        (record-credit-event caller "INIT" u0 INITIAL-CREDIT-SCORE none none)
        (ok true)
    )
)

(define-public (request-loan
        (amount uint)
        (duration uint)
    )
    (let (
            (caller tx-sender)
            (current-time burn-block-height)
            (user-data (unwrap! (map-get? UserCreditScores caller) (err ERR-USER-NOT-FOUND)))
        )
        (asserts! (>= (get score user-data) MIN-CREDIT-SCORE)
            (err ERR-INSUFFICIENT-SCORE)
        )
        (asserts! (> amount u0) (err ERR-INVALID-AMOUNT))
        (var-set loan-counter (+ (var-get loan-counter) u1))
        (map-set Loans (var-get loan-counter) {
            borrower: caller,
            amount: amount,
            due-date: (+ current-time duration),
            repaid: false,
            repayment-date: none,
        })
        (map-set UserCreditScores caller
            (merge user-data { total-loans: (+ (get total-loans user-data) u1) })
        )
        (record-credit-event caller "LOAN" (get score user-data)
            (get score user-data) (some amount)
            (some (var-get loan-counter))
        )
        (ok (var-get loan-counter))
    )
)

(define-public (repay-loan (loan-id uint))
    (let (
            (caller tx-sender)
            (loan (unwrap! (map-get? Loans loan-id) (err ERR-LOAN-NOT-FOUND)))
            (current-time burn-block-height)
            (user-data (unwrap! (map-get? UserCreditScores caller) (err ERR-USER-NOT-FOUND)))
        )
        (asserts! (not (get repaid loan)) (err ERR-LOAN-ALREADY-REPAID))
        (asserts! (is-eq caller (get borrower loan)) (err ERR-NOT-AUTHORIZED))
        (let ((new-score (if (<= current-time (get due-date loan))
                (min MAX-CREDIT-SCORE (+ (get score user-data) SCORE-INCREMENT))
                (max MIN-CREDIT-SCORE (- (get score user-data) SCORE-DECREMENT))
            )))
            (map-set Loans loan-id
                (merge loan {
                    repaid: true,
                    repayment-date: (some current-time),
                })
            )
            (map-set UserCreditScores caller
                (merge user-data {
                    score: new-score,
                    repaid-loans: (+ (get repaid-loans user-data) u1),
                    last-update: current-time,
                })
            )
            (record-credit-event caller "REPAY" (get score user-data) new-score
                (some (get amount loan)) (some loan-id)
            )
            (ok new-score)
        )
    )
)

(define-read-only (get-loan-details (loan-id uint))
    (match (map-get? Loans loan-id)
        loan-data (ok loan-data)
        (err ERR-LOAN-NOT-FOUND)
    )
)

(define-read-only (get-user-stats (user principal))
    (match (map-get? UserCreditScores user)
        user-data (ok {
            score: (get score user-data),
            total-loans: (get total-loans user-data),
            repaid-loans: (get repaid-loans user-data),
            repayment-ratio: (if (is-eq (get total-loans user-data) u0)
                u0
                (/ (* (get repaid-loans user-data) u100)
                    (get total-loans user-data)
                )
            ),
        })
        (err ERR-USER-NOT-FOUND)
    )
)

(define-public (update-credit-score
        (user principal)
        (new-score uint)
    )
    (let ((caller tx-sender))
        (asserts! (is-eq caller (var-get contract-owner))
            (err ERR-NOT-AUTHORIZED)
        )
        (asserts!
            (and (>= new-score MIN-CREDIT-SCORE) (<= new-score MAX-CREDIT-SCORE))
            (err ERR-INVALID-SCORE)
        )
        (match (map-get? UserCreditScores user)
            user-data (begin
                (map-set UserCreditScores user
                    (merge user-data {
                        score: new-score,
                        last-update: burn-block-height,
                    })
                )
                (record-credit-event user "ADMIN_UPDATE" (get score user-data)
                    new-score none none
                )
                (ok true)
            )
            (err ERR-USER-NOT-FOUND)
        )
    )
)

(define-read-only (get-credit-history (history-id uint))
    (match (map-get? CreditHistory history-id)
        history-data (ok history-data)
        (err ERR-HISTORY-NOT-FOUND)
    )
)

(define-read-only (get-total-history-count)
    (ok (var-get history-counter))
)

(define-read-only (get-latest-user-history (user principal))
    (match (map-get? UserLatestHistory user)
        history-id (match (map-get? CreditHistory history-id)
            history-data (ok {
                id: history-id,
                user: (get user history-data),
                event-type: (get event-type history-data),
                score-before: (get score-before history-data),
                score-after: (get score-after history-data),
                amount: (get amount history-data),
                loan-id: (get loan-id history-data),
                timestamp: (get timestamp history-data),
            })
            (err ERR-HISTORY-NOT-FOUND)
        )
        (err ERR-HISTORY-NOT-FOUND)
    )
)

(define-public (request-collateralized-loan
        (amount uint)
        (duration uint)
        (collateral-amount uint)
    )
    (let (
            (caller tx-sender)
            (current-time burn-block-height)
            (required-collateral (/ (* amount COLLATERAL-RATIO) u100))
            (user-data (unwrap! (map-get? UserCreditScores caller) (err ERR-USER-NOT-FOUND)))
        )
        (asserts! (>= (get score user-data) u200) (err ERR-INSUFFICIENT-SCORE))
        (asserts! (> amount u0) (err ERR-INVALID-AMOUNT))
        (asserts! (>= collateral-amount required-collateral)
            (err ERR-INSUFFICIENT-COLLATERAL)
        )
        (match (stx-transfer? collateral-amount caller (as-contract tx-sender))
            success (begin
                (var-set loan-counter (+ (var-get loan-counter) u1))
                (map-set Loans (var-get loan-counter) {
                    borrower: caller,
                    amount: amount,
                    due-date: (+ current-time duration),
                    repaid: false,
                    repayment-date: none,
                })
                (map-set LoanCollateral (var-get loan-counter) {
                    collateral-amount: collateral-amount,
                    collateral-type: "STX",
                    locked: true,
                    liquidated: false,
                })
                (map-set UserCreditScores caller
                    (merge user-data { total-loans: (+ (get total-loans user-data) u1) })
                )
                (record-credit-event caller "COLL_LOAN" (get score user-data)
                    (get score user-data) (some amount)
                    (some (var-get loan-counter))
                )
                (ok (var-get loan-counter))
            )
            error (err ERR-TRANSFER-FAILED)
        )
    )
)

(define-public (repay-collateralized-loan (loan-id uint))
    (let (
            (caller tx-sender)
            (loan (unwrap! (map-get? Loans loan-id) (err ERR-LOAN-NOT-FOUND)))
            (collateral (unwrap! (map-get? LoanCollateral loan-id)
                (err ERR-COLLATERAL-NOT-FOUND)
            ))
            (current-time burn-block-height)
            (user-data (unwrap! (map-get? UserCreditScores caller) (err ERR-USER-NOT-FOUND)))
        )
        (asserts! (not (get repaid loan)) (err ERR-LOAN-ALREADY-REPAID))
        (asserts! (is-eq caller (get borrower loan)) (err ERR-NOT-AUTHORIZED))
        (asserts! (get locked collateral) (err ERR-COLLATERAL-NOT-FOUND))
        (let ((new-score (if (<= current-time (get due-date loan))
                (min MAX-CREDIT-SCORE (+ (get score user-data) SCORE-INCREMENT))
                (max MIN-CREDIT-SCORE (- (get score user-data) SCORE-DECREMENT))
            )))
            (match (as-contract (stx-transfer? (get collateral-amount collateral) tx-sender caller))
                success (begin
                    (map-set Loans loan-id
                        (merge loan {
                            repaid: true,
                            repayment-date: (some current-time),
                        })
                    )
                    (map-set LoanCollateral loan-id
                        (merge collateral { locked: false })
                    )
                    (map-set UserCreditScores caller
                        (merge user-data {
                            score: new-score,
                            repaid-loans: (+ (get repaid-loans user-data) u1),
                            last-update: current-time,
                        })
                    )
                    (record-credit-event caller "COLL_REPAY"
                        (get score user-data) new-score
                        (some (get amount loan)) (some loan-id)
                    )
                    (ok new-score)
                )
                error (err ERR-TRANSFER-FAILED)
            )
        )
    )
)

(define-public (liquidate-loan (loan-id uint))
    (let (
            (caller tx-sender)
            (loan (unwrap! (map-get? Loans loan-id) (err ERR-LOAN-NOT-FOUND)))
            (collateral (unwrap! (map-get? LoanCollateral loan-id)
                (err ERR-COLLATERAL-NOT-FOUND)
            ))
            (current-time burn-block-height)
        )
        (asserts! (not (get repaid loan)) (err ERR-LOAN-ALREADY-REPAID))
        (asserts! (get locked collateral) (err ERR-COLLATERAL-NOT-FOUND))
        (asserts! (> current-time (+ (get due-date loan) u144))
            (err ERR-LOAN-NOT-LIQUIDATABLE)
        )
        (let (
                (liquidation-amount (get collateral-amount collateral))
                (penalty-amount (/ (* liquidation-amount LIQUIDATION-PENALTY) u100))
                (liquidator-reward (- liquidation-amount penalty-amount))
            )
            (match (as-contract (stx-transfer? liquidator-reward tx-sender caller))
                success (begin
                    (map-set LoanCollateral loan-id
                        (merge collateral {
                            locked: false,
                            liquidated: true,
                        })
                    )
                    (map-set Loans loan-id
                        (merge loan {
                            repaid: true,
                            repayment-date: (some current-time),
                        })
                    )
                    (record-credit-event (get borrower loan) "LIQUIDATION" u0 u0
                        (some (get amount loan)) (some loan-id)
                    )
                    (ok liquidator-reward)
                )
                error (err ERR-TRANSFER-FAILED)
            )
        )
    )
)

(define-read-only (get-collateral-details (loan-id uint))
    (match (map-get? LoanCollateral loan-id)
        collateral-data (ok collateral-data)
        (err ERR-COLLATERAL-NOT-FOUND)
    )
)

(define-read-only (is-loan-liquidatable (loan-id uint))
    (match (map-get? Loans loan-id)
        loan-data (begin
            (match (map-get? LoanCollateral loan-id)
                collateral-data (ok (and
                    (not (get repaid loan-data))
                    (get locked collateral-data)
                    (not (get liquidated collateral-data))
                    (> burn-block-height (+ (get due-date loan-data) u144))
                ))
                (err ERR-COLLATERAL-NOT-FOUND)
            )
        )
        (err ERR-LOAN-NOT-FOUND)
    )
)

;; ========================================
;; CREDIT SCORE ANALYTICS & RISK ASSESSMENT
;; ========================================

;; Helper Functions for Analytics
(define-private (calculate-rolling-average
        (user principal)
        (period uint)
    )
    (let (
            (user-data (unwrap! (map-get? UserCreditScores user) {
                sum: u0,
                count: u0,
            }))
            (current-score (get score user-data))
            (history-count (var-get history-counter))
            (target-block (- burn-block-height period))
        )
        (fold calculate-period-score
            (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18
                u19 u20) {
            user: user,
            period: period,
            sum: u0,
            count: u0,
            target-block: target-block,
        })
    )
)

(define-private (calculate-period-score
        (index uint)
        (data {
            user: principal,
            period: uint,
            sum: uint,
            count: uint,
            target-block: uint,
        })
    )
    (let ((history-entry (map-get? CreditHistory index)))
        (match history-entry
            entry (if (and
                    (is-eq (get user entry) (get user data))
                    (>= (get timestamp entry) (get target-block data))
                )
                {
                    user: (get user data),
                    period: (get period data),
                    sum: (+ (get sum data) (get score-after entry)),
                    count: (+ (get count data) u1),
                    target-block: (get target-block data),
                }
                data
            )
            data
        )
    )
)

(define-private (calculate-volatility (user principal))
    (let (
            (user-data (unwrap! (map-get? UserCreditScores user) {
                max-score: u0,
                min-score: u850,
                count: u0,
            }))
            (current-score (get score user-data))
        )
        (fold calculate-volatility-helper
            (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18
                u19 u20) {
            user: user,
            max-score: current-score,
            min-score: current-score,
            count: u0,
        })
    )
)

(define-private (calculate-volatility-helper
        (index uint)
        (data {
            user: principal,
            max-score: uint,
            min-score: uint,
            count: uint,
        })
    )
    (let ((history-entry (map-get? CreditHistory index)))
        (match history-entry
            entry (if (is-eq (get user entry) (get user data))
                {
                    user: (get user data),
                    max-score: (max (get max-score data) (get score-after entry)),
                    min-score: (min (get min-score data) (get score-after entry)),
                    count: (+ (get count data) u1),
                }
                data
            )
            data
        )
    )
)

(define-private (categorize-risk-tier (score uint))
    (if (>= score LOW-RISK-THRESHOLD)
        "LOW"
        (if (>= score MEDIUM-RISK-THRESHOLD)
            "MEDIUM"
            (if (>= score HIGH-RISK-THRESHOLD)
                "HIGH"
                "CRITICAL"
            )
        )
    )
)

(define-private (estimate-default-probability
        (score uint)
        (volatility uint)
    )
    (let (
            (base-risk (if (>= score LOW-RISK-THRESHOLD)
                u5
                (if (>= score MEDIUM-RISK-THRESHOLD)
                    u15
                    (if (>= score HIGH-RISK-THRESHOLD)
                        u35
                        u60
                    )
                )
            ))
            (volatility-risk (/ volatility u10))
        )
        (min u95 (+ base-risk volatility-risk))
    )
)

(define-private (calculate-risk-rate (risk-tier (string-ascii 20)))
    (if (is-eq risk-tier "LOW")
        BASE-INTEREST-RATE
        (if (is-eq risk-tier "MEDIUM")
            (+ BASE-INTEREST-RATE (* RISK-MULTIPLIER u1))
            (if (is-eq risk-tier "HIGH")
                (+ BASE-INTEREST-RATE (* RISK-MULTIPLIER u3))
                (+ BASE-INTEREST-RATE (* RISK-MULTIPLIER u5))
            )
        )
    )
)

;; Analytics Read-Only Functions
(define-read-only (get-credit-score-trend (user principal))
    (let (
            (user-data (unwrap! (map-get? UserCreditScores user) (err ERR-USER-NOT-FOUND)))
            (current-score (get score user-data))
            (rolling-7 (calculate-rolling-average user ROLLING-7DAY))
            (rolling-30 (calculate-rolling-average user ROLLING-30DAY))
            (rolling-90 (calculate-rolling-average user ROLLING-90DAY))
            (volatility (calculate-volatility user))
        )
        (ok {
            current-score: current-score,
            rolling-7day: (if (> (get count rolling-7) u0)
                (/ (get sum rolling-7) (get count rolling-7))
                current-score
            ),
            rolling-30day: (if (> (get count rolling-30) u0)
                (/ (get sum rolling-30) (get count rolling-30))
                current-score
            ),
            rolling-90day: (if (> (get count rolling-90) u0)
                (/ (get sum rolling-90) (get count rolling-90))
                current-score
            ),
            volatility-score: (if (> (get count volatility) u2)
                (- (get max-score volatility) (get min-score volatility))
                u0
            ),
            trend-direction: (if (> current-score
                    (if (> (get count rolling-30) u0)
                        (/ (get sum rolling-30) (get count rolling-30))
                        current-score
                    ))
                "UPWARD"
                (if (< current-score
                        (if (> (get count rolling-30) u0)
                            (/ (get sum rolling-30) (get count rolling-30))
                            current-score
                        ))
                    "DOWNWARD"
                    "STABLE"
                )
            ),
        })
    )
)

(define-read-only (get-risk-assessment (user principal))
    (let (
            (user-data (unwrap! (map-get? UserCreditScores user) (err ERR-USER-NOT-FOUND)))
            (current-score (get score user-data))
            (volatility (calculate-volatility user))
            (vol-score (if (> (get count volatility) u2)
                (- (get max-score volatility) (get min-score volatility))
                u0
            ))
            (risk-tier (categorize-risk-tier current-score))
            (default-prob (estimate-default-probability current-score vol-score))
            (risk-rate (calculate-risk-rate risk-tier))
        )
        (ok {
            risk-tier: risk-tier,
            default-probability: default-prob,
            risk-adjusted-rate: risk-rate,
            volatility-score: vol-score,
            score: current-score,
            stability-rating: (if (< vol-score VOLATILITY-THRESHOLD)
                "STABLE"
                (if (< vol-score (* VOLATILITY-THRESHOLD u2))
                    "MODERATE"
                    "VOLATILE"
                )
            ),
        })
    )
)

(define-read-only (get-portfolio-analytics)
    (let (
            (user-list (fold collect-unique-users
                (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17
                    u18 u19 u20)
                (list)
            ))
            (risk-stats (fold analyze-user-risk user-list {
                low-risk: u0,
                medium-risk: u0,
                high-risk: u0,
                critical-risk: u0,
                total-score: u0,
                user-count: u0,
            }))
        )
        (ok {
            total-users: (get user-count risk-stats),
            low-risk-count: (get low-risk risk-stats),
            medium-risk-count: (get medium-risk risk-stats),
            high-risk-count: (get high-risk risk-stats),
            critical-risk-count: (get critical-risk risk-stats),
            average-score: (if (> (get user-count risk-stats) u0)
                (/ (get total-score risk-stats) (get user-count risk-stats))
                u0
            ),
            portfolio-health: (calculate-portfolio-health (get user-count risk-stats) risk-stats),
            analysis-timestamp: burn-block-height,
        })
    )
)

(define-private (collect-unique-users
        (index uint)
        (users (list 20 principal))
    )
    (match (map-get? CreditHistory index)
        entry (let ((user (get user entry)))
            (if (is-none (index-of users user))
                (unwrap! (as-max-len? (append users user) u20) users)
                users
            )
        )
        users
    )
)

(define-private (analyze-user-risk
        (user principal)
        (stats {
            low-risk: uint,
            medium-risk: uint,
            high-risk: uint,
            critical-risk: uint,
            total-score: uint,
            user-count: uint,
        })
    )
    (match (map-get? UserCreditScores user)
        user-data (let (
                (score (get score user-data))
                (risk-tier (categorize-risk-tier score))
            )
            {
                low-risk: (+ (get low-risk stats)
                    (if (is-eq risk-tier "LOW")
                        u1
                        u0
                    )),
                medium-risk: (+ (get medium-risk stats)
                    (if (is-eq risk-tier "MEDIUM")
                        u1
                        u0
                    )),
                high-risk: (+ (get high-risk stats)
                    (if (is-eq risk-tier "HIGH")
                        u1
                        u0
                    )),
                critical-risk: (+ (get critical-risk stats)
                    (if (is-eq risk-tier "CRITICAL")
                        u1
                        u0
                    )),
                total-score: (+ (get total-score stats) score),
                user-count: (+ (get user-count stats) u1),
            }
        )
        stats
    )
)

(define-private (calculate-portfolio-health
        (total-users uint)
        (risk-stats {
            low-risk: uint,
            medium-risk: uint,
            high-risk: uint,
            critical-risk: uint,
            total-score: uint,
            user-count: uint,
        })
    )
    (if (is-eq total-users u0)
        u100
        (let (
                (low-weight u4)
                (medium-weight u3)
                (high-weight u2)
                (critical-weight u1)
                (weighted-score (+ (* (get low-risk risk-stats) low-weight)
                    (* (get medium-risk risk-stats) medium-weight)
                    (* (get high-risk risk-stats) high-weight)
                    (* (get critical-risk risk-stats) critical-weight)
                ))
                (max-possible (* total-users low-weight))
            )
            (if (> max-possible u0)
                (/ (* weighted-score u100) max-possible)
                u0
            )
        )
    )
)

(define-read-only (get-user-performance-metrics (user principal))
    (let (
            (user-data (unwrap! (map-get? UserCreditScores user) (err ERR-USER-NOT-FOUND)))
            (total-loans (get total-loans user-data))
            (repaid-loans (get repaid-loans user-data))
            (repayment-ratio (if (> total-loans u0)
                (/ (* repaid-loans u100) total-loans)
                u0
            ))
        )
        (ok {
            total-loans: total-loans,
            repaid-loans: repaid-loans,
            outstanding-loans: (- total-loans repaid-loans),
            repayment-success-rate: repayment-ratio,
            performance-category: (if (>= repayment-ratio u90)
                "EXCELLENT"
                (if (>= repayment-ratio u70)
                    "GOOD"
                    (if (>= repayment-ratio u50)
                        "FAIR"
                        "POOR"
                    )
                )
            ),
            credit-score: (get score user-data),
            last-activity: (get last-update user-data),
        })
    )
)

(define-read-only (predict-score-trend (user principal))
    (match (get-credit-score-trend user)
        trend-data (let (
                (current (get current-score trend-data))
                (rolling-30 (get rolling-30day trend-data))
                (volatility (get volatility-score trend-data))
                (direction (get trend-direction trend-data))
            )
            (ok {
                current-score: current,
                predicted-30day: (if (is-eq direction "UPWARD")
                    (min MAX-CREDIT-SCORE (+ current (/ volatility u4)))
                    (if (is-eq direction "DOWNWARD")
                        (max MIN-CREDIT-SCORE (- current (/ volatility u4)))
                        current
                    )
                ),
                confidence-level: (if (< volatility VOLATILITY-THRESHOLD)
                    u85
                    (if (< volatility (* VOLATILITY-THRESHOLD u2))
                        u65
                        u40
                    )
                ),
                trend-strength: (if (> volatility u0)
                    (if (>= current rolling-30)
                        (- current rolling-30)
                        (- rolling-30 current)
                    )
                    u0
                ),
                recommendation: (if (< current MEDIUM-RISK-THRESHOLD)
                    "IMPROVE_REPAYMENT"
                    (if (< volatility VOLATILITY-THRESHOLD)
                        "MAINTAIN_STABILITY"
                        "REDUCE_RISK"
                    )
                ),
            })
        )
        error (err error)
    )
)

(define-read-only (calculate-risk-adjusted-rate
        (user principal)
        (base-amount uint)
    )
    (match (get-risk-assessment user)
        risk-data (let (
                (risk-rate (get risk-adjusted-rate risk-data))
                (adjusted-amount (/ (* base-amount (+ u100 risk-rate)) u100))
            )
            (ok {
                base-amount: base-amount,
                risk-rate: risk-rate,
                adjusted-amount: adjusted-amount,
                risk-tier: (get risk-tier risk-data),
                default-probability: (get default-probability risk-data),
            })
        )
        error (err error)
    )
)
