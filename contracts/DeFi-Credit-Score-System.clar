(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-SCORE (err u101))
(define-constant ERR-USER-NOT-FOUND (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-LOAN-NOT-FOUND (err u104))
(define-constant ERR-LOAN-ALREADY-REPAID (err u105))
(define-constant ERR-INSUFFICIENT-SCORE (err u106))

(define-constant ADMIN-ADDRESS 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
(define-constant MIN-CREDIT-SCORE u300)
(define-constant MAX-CREDIT-SCORE u850)
(define-constant INITIAL-CREDIT-SCORE u500)
(define-constant SCORE-INCREMENT u10)
(define-constant SCORE-DECREMENT u20)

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
        (ok (map-set UserCreditScores caller {
            score: INITIAL-CREDIT-SCORE,
            total-loans: u0,
            repaid-loans: u0,
            last-update: burn-block-height,
        }))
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
            user-data (ok (map-set UserCreditScores user
                (merge user-data {
                    score: new-score,
                    last-update: burn-block-height,
                })
            ))
            (err ERR-USER-NOT-FOUND)
        )
    )
)
