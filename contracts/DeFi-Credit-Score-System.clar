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

(define-constant ADMIN-ADDRESS 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
(define-constant MIN-CREDIT-SCORE u300)
(define-constant MAX-CREDIT-SCORE u850)
(define-constant INITIAL-CREDIT-SCORE u500)
(define-constant SCORE-INCREMENT u10)
(define-constant SCORE-DECREMENT u20)
(define-constant COLLATERAL-RATIO u150)
(define-constant LIQUIDATION-THRESHOLD u120)
(define-constant LIQUIDATION-PENALTY u10)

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
        (map-set CreditHistory (var-get history-counter) {
            user: user,
            event-type: event-type,
            score-before: score-before,
            score-after: score-after,
            amount: amount,
            loan-id: loan-id,
            timestamp: burn-block-height,
        })
        (var-get history-counter)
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
