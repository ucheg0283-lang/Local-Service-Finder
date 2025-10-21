;; Review Aggregator Contract
;; Manages review and rating ecosystem for service providers

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_EXISTS (err u202))
(define-constant ERR_INVALID_PARAMS (err u203))
(define-constant ERR_INVALID_RATING (err u204))
(define-constant ERR_REVIEW_EXISTS (err u205))
(define-constant ERR_NOT_COMPLETED (err u206))
(define-constant MIN_RATING u1)
(define-constant MAX_RATING u5)
(define-constant REVIEW_REWARD u100000) ;; 0.1 STX reward for quality reviews
(define-constant MIN_REVIEW_LENGTH u10)
(define-constant MAX_REVIEWS_PER_PROVIDER u1000)

;; Data Variables
(define-data-var next-review-id uint u1)
(define-data-var total-reviews uint u0)
(define-data-var reward-pool uint u0)

;; Review structure
(define-map reviews
    uint
    {
        booking-id: uint,
        provider-id: uint,
        reviewer: principal,
        rating: uint,
        quality-score: uint,
        punctuality-score: uint,
        communication-score: uint,
        value-score: uint,
        comment: (string-ascii 1000),
        created-at: uint,
        verified: bool,
        helpful-votes: uint,
        response: (optional (string-ascii 500)),
        flagged: bool,
        incentive-paid: bool
    }
)

;; Provider rating summary
(define-map provider-ratings
    uint
    {
        total-reviews: uint,
        average-rating: uint,
        quality-average: uint,
        punctuality-average: uint,
        communication-average: uint,
        value-average: uint,
        rating-distribution: (list 5 uint),
        last-updated: uint,
        reputation-score: uint
    }
)

;; Review authenticity verification
(define-map review-verification
    { reviewer: principal, provider-id: uint }
    { booking-id: uint, review-count: uint, last-review: uint }
)

;; Review responses from providers
(define-map provider-responses
    uint ;; review-id
    {
        provider: principal,
        response: (string-ascii 500),
        created-at: uint
    }
)

;; Helpful votes tracking
(define-map review-votes
    { review-id: uint, voter: principal }
    { helpful: bool, created-at: uint }
)

;; Review moderation and flagging
(define-map review-flags
    uint ;; review-id
    {
        reporter: principal,
        reason: (string-ascii 100),
        created-at: uint,
        resolved: bool
    }
)

;; Provider reviews list for efficient querying
(define-map provider-review-ids
    uint ;; provider-id
    (list 200 uint)
)

;; Private Functions

;; Calculate weighted average rating (simplified implementation)
(define-private (calculate-weighted-average (ratings (list 5 uint)) (weights (list 5 uint)))
    ;; For now, return simple average of first element of ratings
    (if (> (len ratings) u0)
        (unwrap-panic (element-at ratings u0))
        u0
    )
)

;; Update provider rating statistics
(define-private (update-provider-stats (provider-id uint) (new-rating uint) (quality uint) (punctuality uint) (communication uint) (value uint))
    (let 
        (
            (current-stats (default-to {
                total-reviews: u0,
                average-rating: u0,
                quality-average: u0,
                punctuality-average: u0,
                communication-average: u0,
                value-average: u0,
                rating-distribution: (list u0 u0 u0 u0 u0),
                last-updated: u0,
                reputation-score: u0
            } (map-get? provider-ratings provider-id)))
            (current-total-reviews (get total-reviews current-stats))
            (new-total (+ current-total-reviews u1))
            (new-avg (/ (+ (* (get average-rating current-stats) current-total-reviews) new-rating) new-total))
            (new-quality-avg (/ (+ (* (get quality-average current-stats) current-total-reviews) quality) new-total))
            (new-punctuality-avg (/ (+ (* (get punctuality-average current-stats) current-total-reviews) punctuality) new-total))
            (new-communication-avg (/ (+ (* (get communication-average current-stats) current-total-reviews) communication) new-total))
            (new-value-avg (/ (+ (* (get value-average current-stats) current-total-reviews) value) new-total))
            (distribution (get rating-distribution current-stats))
            (new-distribution (update-rating-distribution distribution new-rating))
            (reputation-score (calculate-reputation-score new-avg new-total))
        )
        (map-set provider-ratings provider-id {
            total-reviews: new-total,
            average-rating: new-avg,
            quality-average: new-quality-avg,
            punctuality-average: new-punctuality-avg,
            communication-average: new-communication-avg,
            value-average: new-value-avg,
            rating-distribution: new-distribution,
            last-updated: stacks-block-height,
            reputation-score: reputation-score
        })
    )
)

;; Update rating distribution array
(define-private (update-rating-distribution (distribution (list 5 uint)) (rating uint))
    (if (and (>= rating u1) (<= rating u5))
        (let ((index (- rating u1)))
            ;; Manually update distribution list based on rating (simplified approach)
            (if (is-eq rating u1)
                (list (+ (unwrap-panic (element-at distribution u0)) u1) 
                      (unwrap-panic (element-at distribution u1))
                      (unwrap-panic (element-at distribution u2))
                      (unwrap-panic (element-at distribution u3))
                      (unwrap-panic (element-at distribution u4)))
                (if (is-eq rating u2)
                    (list (unwrap-panic (element-at distribution u0))
                          (+ (unwrap-panic (element-at distribution u1)) u1)
                          (unwrap-panic (element-at distribution u2))
                          (unwrap-panic (element-at distribution u3))
                          (unwrap-panic (element-at distribution u4)))
                    (if (is-eq rating u3)
                        (list (unwrap-panic (element-at distribution u0))
                              (unwrap-panic (element-at distribution u1))
                              (+ (unwrap-panic (element-at distribution u2)) u1)
                              (unwrap-panic (element-at distribution u3))
                              (unwrap-panic (element-at distribution u4)))
                        (if (is-eq rating u4)
                            (list (unwrap-panic (element-at distribution u0))
                                  (unwrap-panic (element-at distribution u1))
                                  (unwrap-panic (element-at distribution u2))
                                  (+ (unwrap-panic (element-at distribution u3)) u1)
                                  (unwrap-panic (element-at distribution u4)))
                            (list (unwrap-panic (element-at distribution u0))
                                  (unwrap-panic (element-at distribution u1))
                                  (unwrap-panic (element-at distribution u2))
                                  (unwrap-panic (element-at distribution u3))
                                  (+ (unwrap-panic (element-at distribution u4)) u1))
                        )
                    )
                )
            )
        )
        distribution
    )
)

;; Calculate reputation score based on ratings and review count
(define-private (calculate-reputation-score (average-rating uint) (review-count uint))
    (let 
        (
            (base-score (* average-rating u100))
            (volume-bonus-calc (* review-count u5))
            (volume-bonus (if (> volume-bonus-calc u200) u200 volume-bonus-calc))
            (consistency-score (if (>= average-rating u400) u50 u0))
        )
        (+ base-score volume-bonus consistency-score)
    )
)

;; Check if review is eligible for incentive
(define-private (is-review-eligible-for-incentive (review-length uint) (rating-variance uint))
    (and 
        (>= review-length MIN_REVIEW_LENGTH)
        (<= rating-variance u100) ;; Prevents extremely biased reviews
    )
)

;; Calculate rating variance for quality assessment
(define-private (calculate-rating-variance (scores (list 4 uint)))
    (let 
        (
            (score1 (unwrap-panic (element-at scores u0)))
            (score2 (unwrap-panic (element-at scores u1)))
            (score3 (unwrap-panic (element-at scores u2)))
            (score4 (unwrap-panic (element-at scores u3)))
            (avg (/ (+ score1 score2 score3 score4) u4))
            (diff1 (if (> score1 avg) (- score1 avg) (- avg score1)))
            (diff2 (if (> score2 avg) (- score2 avg) (- avg score2)))
            (diff3 (if (> score3 avg) (- score3 avg) (- avg score3)))
            (diff4 (if (> score4 avg) (- score4 avg) (- avg score4)))
        )
        (/ (+ (* diff1 u10) (* diff2 u10) (* diff3 u10) (* diff4 u10)) u4)
    )
)

;; Public Functions

;; Submit a review for a completed service
(define-public (submit-review
    (booking-id uint)
    (provider-id uint)
    (rating uint)
    (quality-score uint)
    (punctuality-score uint)
    (communication-score uint)
    (value-score uint)
    (comment (string-ascii 1000))
)
    (let 
        (
            (review-id (var-get next-review-id))
            (scores (list quality-score punctuality-score communication-score value-score))
            (rating-variance (calculate-rating-variance scores))
            (review-length (len comment))
            (eligible-for-incentive (is-review-eligible-for-incentive review-length rating-variance))
        )
        ;; Validate parameters
        (asserts! (and (>= rating MIN_RATING) (<= rating MAX_RATING)) ERR_INVALID_RATING)
        (asserts! (and (>= quality-score MIN_RATING) (<= quality-score MAX_RATING)) ERR_INVALID_RATING)
        (asserts! (and (>= punctuality-score MIN_RATING) (<= punctuality-score MAX_RATING)) ERR_INVALID_RATING)
        (asserts! (and (>= communication-score MIN_RATING) (<= communication-score MAX_RATING)) ERR_INVALID_RATING)
        (asserts! (and (>= value-score MIN_RATING) (<= value-score MAX_RATING)) ERR_INVALID_RATING)
        (asserts! (> (len comment) u0) ERR_INVALID_PARAMS)
        
        ;; Check if review already exists for this booking (simplified check)
        ;; Note: In a full implementation, we'd check all existing reviews for this booking
        
        ;; Create review record
        (map-set reviews review-id {
            booking-id: booking-id,
            provider-id: provider-id,
            reviewer: tx-sender,
            rating: rating,
            quality-score: quality-score,
            punctuality-score: punctuality-score,
            communication-score: communication-score,
            value-score: value-score,
            comment: comment,
            created-at: stacks-block-height,
            verified: false, ;; Will be verified through booking validation
            helpful-votes: u0,
            response: none,
            flagged: false,
            incentive-paid: false
        })
        
        ;; Update provider statistics
        (update-provider-stats provider-id rating quality-score punctuality-score communication-score value-score)
        
        ;; Update verification tracking
        (match (map-get? review-verification { reviewer: tx-sender, provider-id: provider-id })
            verification
            (map-set review-verification { reviewer: tx-sender, provider-id: provider-id }
                (merge verification {
                    review-count: (+ (get review-count verification) u1),
                    last-review: stacks-block-height
                })
            )
            (map-set review-verification { reviewer: tx-sender, provider-id: provider-id } {
                booking-id: booking-id,
                review-count: u1,
                last-review: stacks-block-height
            })
        )
        
        ;; Add review to provider's review list
        (match (map-get? provider-review-ids provider-id)
            existing-reviews
            (map-set provider-review-ids provider-id 
                (unwrap-panic (as-max-len? (append existing-reviews review-id) u200))
            )
            (map-set provider-review-ids provider-id (list review-id))
        )
        
        ;; Pay incentive for quality reviews
        (if (and eligible-for-incentive (>= (var-get reward-pool) REVIEW_REWARD))
            (begin
                (try! (as-contract (stx-transfer? REVIEW_REWARD tx-sender tx-sender)))
                (map-set reviews review-id 
                    (merge (unwrap-panic (map-get? reviews review-id)) { incentive-paid: true })
                )
                (var-set reward-pool (- (var-get reward-pool) REVIEW_REWARD))
            )
            true
        )
        
        ;; Update counters
        (var-set next-review-id (+ review-id u1))
        (var-set total-reviews (+ (var-get total-reviews) u1))
        
        (ok review-id)
    )
)

;; Provider response to a review
(define-public (respond-to-review (review-id uint) (response (string-ascii 500)))
    (let 
        (
            (review (unwrap! (map-get? reviews review-id) ERR_NOT_FOUND))
        )
        (asserts! (> (len response) u0) ERR_INVALID_PARAMS)
        ;; Note: In a real implementation, we'd verify the provider owns the service
        ;; For now, we allow any principal to respond (could be improved with provider verification)
        
        (map-set provider-responses review-id {
            provider: tx-sender,
            response: response,
            created-at: stacks-block-height
        })
        
        ;; Update review with response reference
        (map-set reviews review-id 
            (merge review { response: (some response) })
        )
        
        (ok true)
    )
)

;; Vote on review helpfulness
(define-public (vote-on-review (review-id uint) (helpful bool))
    (let 
        (
            (review (unwrap! (map-get? reviews review-id) ERR_NOT_FOUND))
            (existing-vote (map-get? review-votes { review-id: review-id, voter: tx-sender }))
        )
        ;; Prevent multiple votes from same user
        (asserts! (is-none existing-vote) ERR_ALREADY_EXISTS)
        
        ;; Record vote
        (map-set review-votes { review-id: review-id, voter: tx-sender } {
            helpful: helpful,
            created-at: stacks-block-height
        })
        
        ;; Update review helpful count if positive vote
        (if helpful
            (map-set reviews review-id 
                (merge review { helpful-votes: (+ (get helpful-votes review) u1) })
            )
            true
        )
        
        (ok true)
    )
)

;; Flag a review for moderation
(define-public (flag-review (review-id uint) (reason (string-ascii 100)))
    (let 
        (
            (review (unwrap! (map-get? reviews review-id) ERR_NOT_FOUND))
        )
        (asserts! (> (len reason) u0) ERR_INVALID_PARAMS)
        
        (map-set review-flags review-id {
            reporter: tx-sender,
            reason: reason,
            created-at: stacks-block-height,
            resolved: false
        })
        
        ;; Mark review as flagged
        (map-set reviews review-id 
            (merge review { flagged: true })
        )
        
        (ok true)
    )
)

;; Add funds to reward pool (contract owner only)
(define-public (fund-reward-pool (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set reward-pool (+ (var-get reward-pool) amount))
        (ok (var-get reward-pool))
    )
)

;; Read-only Functions

;; Get review by ID
(define-read-only (get-review (review-id uint))
    (map-get? reviews review-id)
)

;; Get provider rating summary
(define-read-only (get-provider-rating (provider-id uint))
    (map-get? provider-ratings provider-id)
)

;; Get reviews for a provider
(define-read-only (get-provider-reviews (provider-id uint))
    (match (map-get? provider-review-ids provider-id)
        review-ids (ok review-ids)
        (ok (list))
    )
)

;; Get review verification info
(define-read-only (get-review-verification (reviewer principal) (provider-id uint))
    (map-get? review-verification { reviewer: reviewer, provider-id: provider-id })
)

;; Get provider response to review
(define-read-only (get-provider-response (review-id uint))
    (map-get? provider-responses review-id)
)

;; Get review vote by user
(define-read-only (get-review-vote (review-id uint) (voter principal))
    (map-get? review-votes { review-id: review-id, voter: voter })
)

;; Get flagging info for review
(define-read-only (get-review-flag (review-id uint))
    (map-get? review-flags review-id)
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    (ok {
        total-reviews: (var-get total-reviews),
        reward-pool: (var-get reward-pool),
        next-review-id: (var-get next-review-id)
    })
)

;; Get top-rated providers (simplified implementation)
(define-read-only (get-top-providers (limit uint))
    ;; In a full implementation, this would return sorted providers by reputation
    ;; For now, returns a placeholder structure
    (ok "Top providers query - implementation needed")
)
