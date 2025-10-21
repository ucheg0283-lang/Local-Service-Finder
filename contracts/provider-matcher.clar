;; Provider Matcher Contract
;; Core matching logic between users and service providers

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_PARAMS (err u103))
(define-constant ERR_INSUFFICIENT_FUNDS (err u104))
(define-constant ERR_SERVICE_NOT_AVAILABLE (err u105))
(define-constant ERR_INVALID_STATUS (err u106))
(define-constant MIN_ESCROW_AMOUNT u1000000) ;; 1 STX minimum
(define-constant MAX_PROVIDERS_PER_REQUEST u50)
(define-constant PLATFORM_FEE_PERCENT u250) ;; 2.5% fee

;; Data Variables
(define-data-var next-provider-id uint u1)
(define-data-var next-request-id uint u1)
(define-data-var next-booking-id uint u1)
(define-data-var platform-balance uint u0)

;; Provider profile structure
(define-map providers
    uint
    {
        owner: principal,
        name: (string-ascii 100),
        category: (string-ascii 50),
        location: (string-ascii 100),
        hourly-rate: uint,
        availability: bool,
        rating: uint,
        total-reviews: uint,
        services-completed: uint,
        created-at: uint,
        verified: bool,
        skills: (list 10 (string-ascii 50)),
        contact-info: (string-ascii 200)
    }
)

;; Service request structure
(define-map service-requests
    uint
    {
        requester: principal,
        category: (string-ascii 50),
        description: (string-ascii 500),
        location: (string-ascii 100),
        budget: uint,
        status: (string-ascii 20),
        created-at: uint,
        deadline: uint,
        matched-providers: (list 10 uint),
        selected-provider: (optional uint)
    }
)

;; Booking/escrow structure
(define-map bookings
    uint
    {
        request-id: uint,
        provider-id: uint,
        customer: principal,
        provider: principal,
        amount: uint,
        status: (string-ascii 20),
        created-at: uint,
        completed-at: (optional uint),
        dispute: bool
    }
)

;; Provider availability tracking
(define-map provider-availability
    { provider-id: uint, date: uint }
    { available: bool, booked-slots: uint }
)

;; Provider-category mapping for efficient matching
(define-map category-providers
    (string-ascii 50)
    (list 100 uint)
)

;; Private Functions

;; Calculate platform fee
(define-private (calculate-platform-fee (amount uint))
    (/ (* amount PLATFORM_FEE_PERCENT) u10000)
)

;; Get provider rating score (0-1000)
(define-private (get-provider-score (provider-id uint))
    (match (map-get? providers provider-id)
        provider (+ (* (get rating provider) u10)
                   (* (get services-completed provider) u2)
                   (if (get verified provider) u50 u0))
        u0
    )
)

;; Check if provider matches request criteria
(define-private (provider-matches-request (provider-id uint) (request-id uint))
    (match (map-get? providers provider-id)
        provider 
        (match (map-get? service-requests request-id)
            request 
            (and 
                (is-eq (get category provider) (get category request))
                (get availability provider)
                (<= (get hourly-rate provider) (get budget request))
            )
            false
        )
        false
    )
)

;; Sort providers by score (simplified version)
(define-private (get-best-providers (provider-list (list 50 uint)))
    ;; Returns top providers based on score - simplified implementation
    (filter is-provider-available provider-list)
)

;; Check if provider is available
(define-private (is-provider-available (provider-id uint))
    (match (map-get? providers provider-id)
        provider (get availability provider)
        false
    )
)

;; Public Functions

;; Register a new service provider
(define-public (register-provider 
    (name (string-ascii 100))
    (category (string-ascii 50))
    (location (string-ascii 100))
    (hourly-rate uint)
    (skills (list 10 (string-ascii 50)))
    (contact-info (string-ascii 200))
)
    (let 
        (
            (provider-id (var-get next-provider-id))
        )
        (asserts! (> (len name) u0) ERR_INVALID_PARAMS)
        (asserts! (> (len category) u0) ERR_INVALID_PARAMS)
        (asserts! (> hourly-rate u0) ERR_INVALID_PARAMS)
        
        (map-set providers provider-id {
            owner: tx-sender,
            name: name,
            category: category,
            location: location,
            hourly-rate: hourly-rate,
            availability: true,
            rating: u500, ;; Start with middle rating
            total-reviews: u0,
            services-completed: u0,
            created-at: stacks-block-height,
            verified: false,
            skills: skills,
            contact-info: contact-info
        })
        
        ;; Update category mapping
        (match (map-get? category-providers category)
            existing-list 
            (map-set category-providers category (unwrap-panic (as-max-len? (append existing-list provider-id) u100)))
            (map-set category-providers category (list provider-id))
        )
        
        (var-set next-provider-id (+ provider-id u1))
        (ok provider-id)
    )
)

;; Create a service request
(define-public (create-service-request
    (category (string-ascii 50))
    (description (string-ascii 500))
    (location (string-ascii 100))
    (budget uint)
    (deadline uint)
)
    (let 
        (
            (request-id (var-get next-request-id))
        )
        (asserts! (> (len category) u0) ERR_INVALID_PARAMS)
        (asserts! (> (len description) u0) ERR_INVALID_PARAMS)
        (asserts! (> budget u0) ERR_INVALID_PARAMS)
        (asserts! (> deadline stacks-block-height) ERR_INVALID_PARAMS)
        
        (map-set service-requests request-id {
            requester: tx-sender,
            category: category,
            description: description,
            location: location,
            budget: budget,
            status: "open",
            created-at: stacks-block-height,
            deadline: deadline,
            matched-providers: (list),
            selected-provider: none
        })
        
        (var-set next-request-id (+ request-id u1))
        (ok request-id)
    )
)

;; Match providers to a service request
(define-public (match-providers-to-request (request-id uint))
    (let 
        (
            (request (unwrap! (map-get? service-requests request-id) ERR_NOT_FOUND))
            (category-provider-list (default-to (list) (map-get? category-providers (get category request))))
        )
        (asserts! (is-eq (get requester request) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status request) "open") ERR_INVALID_STATUS)
        
        ;; For now, return a simplified list of available providers
        (let 
            (
                (available-providers (filter is-provider-available category-provider-list))
            )
            (map-set service-requests request-id 
                (merge request { matched-providers: (unwrap-panic (as-max-len? available-providers u10)) })
            )
            
            (ok available-providers)
        )
    )
)

;; Select a provider for a service request and create escrow
(define-public (select-provider-and-create-escrow (request-id uint) (provider-id uint))
    (let 
        (
            (request (unwrap! (map-get? service-requests request-id) ERR_NOT_FOUND))
            (provider (unwrap! (map-get? providers provider-id) ERR_NOT_FOUND))
            (booking-id (var-get next-booking-id))
            (escrow-amount (get budget request))
            (platform-fee (calculate-platform-fee escrow-amount))
            (provider-amount (- escrow-amount platform-fee))
        )
        (asserts! (is-eq (get requester request) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status request) "open") ERR_INVALID_STATUS)
        (asserts! (>= escrow-amount MIN_ESCROW_AMOUNT) ERR_INSUFFICIENT_FUNDS)
        (asserts! (get availability provider) ERR_SERVICE_NOT_AVAILABLE)
        
        ;; Transfer funds to contract for escrow
        (try! (stx-transfer? escrow-amount tx-sender (as-contract tx-sender)))
        
        ;; Update request status and selected provider
        (map-set service-requests request-id 
            (merge request { 
                status: "matched",
                selected-provider: (some provider-id)
            })
        )
        
        ;; Create booking record
        (map-set bookings booking-id {
            request-id: request-id,
            provider-id: provider-id,
            customer: tx-sender,
            provider: (get owner provider),
            amount: provider-amount,
            status: "active",
            created-at: stacks-block-height,
            completed-at: none,
            dispute: false
        })
        
        ;; Update provider availability
        (map-set providers provider-id 
            (merge provider { availability: false })
        )
        
        ;; Update platform balance
        (var-set platform-balance (+ (var-get platform-balance) platform-fee))
        
        (var-set next-booking-id (+ booking-id u1))
        (ok booking-id)
    )
)

;; Complete service and release escrow
(define-public (complete-service (booking-id uint))
    (let 
        (
            (booking (unwrap! (map-get? bookings booking-id) ERR_NOT_FOUND))
            (provider (unwrap! (map-get? providers (get provider-id booking)) ERR_NOT_FOUND))
        )
        (asserts! (or (is-eq tx-sender (get customer booking)) 
                     (is-eq tx-sender (get provider booking))) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status booking) "active") ERR_INVALID_STATUS)
        (asserts! (not (get dispute booking)) ERR_INVALID_STATUS)
        
        ;; Release payment to provider
        (try! (as-contract (stx-transfer? (get amount booking) tx-sender (get provider booking))))
        
        ;; Update booking status
        (map-set bookings booking-id 
            (merge booking { 
                status: "completed",
                completed-at: (some stacks-block-height)
            })
        )
        
        ;; Update provider stats
        (map-set providers (get provider-id booking)
            (merge provider { 
                availability: true,
                services-completed: (+ (get services-completed provider) u1)
            })
        )
        
        (ok true)
    )
)

;; Get provider by ID
(define-read-only (get-provider (provider-id uint))
    (map-get? providers provider-id)
)

;; Get service request by ID
(define-read-only (get-service-request (request-id uint))
    (map-get? service-requests request-id)
)

;; Get booking by ID
(define-read-only (get-booking (booking-id uint))
    (map-get? bookings booking-id)
)

;; Get providers in category
(define-read-only (get-providers-in-category (category (string-ascii 50)))
    (default-to (list) (map-get? category-providers category))
)

;; Get platform balance (only owner)
(define-read-only (get-platform-balance)
    (if (is-eq tx-sender CONTRACT_OWNER)
        (ok (var-get platform-balance))
        ERR_UNAUTHORIZED
    )
)

;; Update provider availability
(define-public (update-provider-availability (provider-id uint) (available bool))
    (let 
        (
            (provider (unwrap! (map-get? providers provider-id) ERR_NOT_FOUND))
        )
        (asserts! (is-eq tx-sender (get owner provider)) ERR_UNAUTHORIZED)
        
        (map-set providers provider-id 
            (merge provider { availability: available })
        )
        
        (ok true)
    )
)
