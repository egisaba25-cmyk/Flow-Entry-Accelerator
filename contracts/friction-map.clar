;; friction-map.clar
;; Learns typical stumbling steps and removes them
;; Tracks friction points during session initialization to accelerate flow entry

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-severity (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-input (err u105))

;; Severity levels for friction points
(define-constant severity-low u1)
(define-constant severity-medium u2)
(define-constant severity-high u3)
(define-constant severity-critical u4)

;; Data Variables
(define-data-var friction-counter uint u0)
(define-data-var total-resolutions uint u0)
(define-data-var global-friction-score uint u0)

;; Data Maps
;; Main friction point storage
(define-map friction-points
  { friction-id: uint }
  {
    owner: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    severity: uint,
    frequency: uint,
    created-at: uint,
    last-occurred: uint,
    resolved: bool,
    resolution-notes: (string-ascii 500)
  }
)

;; User-specific friction patterns
(define-map user-friction-patterns
  { user: principal }
  {
    total-friction-points: uint,
    total-occurrences: uint,
    average-severity: uint,
    last-session-time: uint,
    resolution-rate: uint
  }
)

;; Friction categories for better organization
(define-map friction-categories
  { category-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    friction-count: uint
  }
)

;; Category assignment for friction points
(define-map friction-category-mapping
  { friction-id: uint }
  { category-id: uint }
)

;; Resolution strategies storage
(define-map resolution-strategies
  { strategy-id: uint }
  {
    friction-id: uint,
    strategy: (string-ascii 500),
    effectiveness-score: uint,
    times-used: uint,
    created-by: principal
  }
)

;; Read-only functions

;; Get friction point details
(define-read-only (get-friction-point (friction-id uint))
  (ok (map-get? friction-points { friction-id: friction-id }))
)

;; Get user friction pattern statistics
(define-read-only (get-user-pattern (user principal))
  (ok (map-get? user-friction-patterns { user: user }))
)

;; Get current friction counter
(define-read-only (get-friction-counter)
  (ok (var-get friction-counter))
)

;; Get global friction score
(define-read-only (get-global-friction-score)
  (ok (var-get global-friction-score))
)

;; Get total resolutions
(define-read-only (get-total-resolutions)
  (ok (var-get total-resolutions))
)

;; Get friction category
(define-read-only (get-friction-category (category-id uint))
  (ok (map-get? friction-categories { category-id: category-id }))
)

;; Get category for a friction point
(define-read-only (get-friction-point-category (friction-id uint))
  (ok (map-get? friction-category-mapping { friction-id: friction-id }))
)

;; Get resolution strategy
(define-read-only (get-resolution-strategy (strategy-id uint))
  (ok (map-get? resolution-strategies { strategy-id: strategy-id }))
)

;; Check if severity level is valid
(define-read-only (is-valid-severity (severity uint))
  (and 
    (>= severity severity-low)
    (<= severity severity-critical)
  )
)

;; Calculate friction impact score
(define-read-only (calculate-friction-impact (friction-id uint))
  (match (map-get? friction-points { friction-id: friction-id })
    friction-data
      (ok (* (get severity friction-data) (get frequency friction-data)))
    (err err-not-found)
  )
)

;; Public functions

;; Register a new friction point
(define-public (register-friction-point 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (severity uint))
  (let
    (
      (new-friction-id (+ (var-get friction-counter) u1))
      (current-block stacks-block-height)
    )
    ;; Validate severity
    (asserts! (is-valid-severity severity) err-invalid-severity)
    
    ;; Create friction point
    (map-set friction-points
      { friction-id: new-friction-id }
      {
        owner: tx-sender,
        title: title,
        description: description,
        severity: severity,
        frequency: u1,
        created-at: current-block,
        last-occurred: current-block,
        resolved: false,
        resolution-notes: ""
      }
    )
    
    ;; Update counter
    (var-set friction-counter new-friction-id)
    
    ;; Update user pattern
    (update-user-pattern-on-register tx-sender severity)
    
    ;; Update global friction score
    (var-set global-friction-score (+ (var-get global-friction-score) severity))
    
    (ok new-friction-id)
  )
)

;; Update friction point severity
(define-public (update-friction-severity (friction-id uint) (new-severity uint))
  (let
    (
      (friction-data (unwrap! (map-get? friction-points { friction-id: friction-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner friction-data) tx-sender) err-unauthorized)
    
    ;; Validate severity
    (asserts! (is-valid-severity new-severity) err-invalid-severity)
    
    ;; Update friction point
    (map-set friction-points
      { friction-id: friction-id }
      (merge friction-data { severity: new-severity })
    )
    
    (ok true)
  )
)

;; Record friction occurrence
(define-public (record-friction-occurrence (friction-id uint))
  (let
    (
      (friction-data (unwrap! (map-get? friction-points { friction-id: friction-id }) err-not-found))
      (current-block stacks-block-height)
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner friction-data) tx-sender) err-unauthorized)
    
    ;; Update frequency and last occurrence
    (map-set friction-points
      { friction-id: friction-id }
      (merge friction-data 
        { 
          frequency: (+ (get frequency friction-data) u1),
          last-occurred: current-block
        }
      )
    )
    
    ;; Update user pattern
    (update-user-pattern-on-occurrence tx-sender)
    
    (ok true)
  )
)

;; Mark friction point as resolved
(define-public (resolve-friction-point 
    (friction-id uint)
    (resolution-notes (string-ascii 500)))
  (let
    (
      (friction-data (unwrap! (map-get? friction-points { friction-id: friction-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner friction-data) tx-sender) err-unauthorized)
    
    ;; Mark as resolved
    (map-set friction-points
      { friction-id: friction-id }
      (merge friction-data 
        { 
          resolved: true,
          resolution-notes: resolution-notes
        }
      )
    )
    
    ;; Update resolution counter
    (var-set total-resolutions (+ (var-get total-resolutions) u1))
    
    ;; Update global friction score (reduce by severity)
    (var-set global-friction-score (- (var-get global-friction-score) (get severity friction-data)))
    
    ;; Update user pattern
    (update-user-resolution-rate tx-sender)
    
    (ok true)
  )
)

;; Create a friction category
(define-public (create-friction-category
    (category-id uint)
    (name (string-ascii 50))
    (description (string-ascii 200)))
  (begin
    ;; Verify no duplicate
    (asserts! (is-none (map-get? friction-categories { category-id: category-id })) err-already-exists)
    
    ;; Create category
    (map-set friction-categories
      { category-id: category-id }
      {
        name: name,
        description: description,
        friction-count: u0
      }
    )
    
    (ok true)
  )
)

;; Assign friction point to category
(define-public (assign-friction-to-category (friction-id uint) (category-id uint))
  (let
    (
      (friction-data (unwrap! (map-get? friction-points { friction-id: friction-id }) err-not-found))
      (category-data (unwrap! (map-get? friction-categories { category-id: category-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner friction-data) tx-sender) err-unauthorized)
    
    ;; Create mapping
    (map-set friction-category-mapping
      { friction-id: friction-id }
      { category-id: category-id }
    )
    
    ;; Update category friction count
    (map-set friction-categories
      { category-id: category-id }
      (merge category-data { friction-count: (+ (get friction-count category-data) u1) })
    )
    
    (ok true)
  )
)

;; Add resolution strategy
(define-public (add-resolution-strategy
    (strategy-id uint)
    (friction-id uint)
    (strategy (string-ascii 500))
    (effectiveness-score uint))
  (let
    (
      (friction-data (unwrap! (map-get? friction-points { friction-id: friction-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner friction-data) tx-sender) err-unauthorized)
    
    ;; Create strategy
    (map-set resolution-strategies
      { strategy-id: strategy-id }
      {
        friction-id: friction-id,
        strategy: strategy,
        effectiveness-score: effectiveness-score,
        times-used: u0,
        created-by: tx-sender
      }
    )
    
    (ok true)
  )
)

;; Private functions

;; Update user pattern on registration
(define-private (update-user-pattern-on-register (user principal) (severity uint))
  (match (map-get? user-friction-patterns { user: user })
    current-pattern
      (map-set user-friction-patterns
        { user: user }
        (merge current-pattern
          {
            total-friction-points: (+ (get total-friction-points current-pattern) u1),
            total-occurrences: (+ (get total-occurrences current-pattern) u1),
            last-session-time: stacks-block-height
          }
        )
      )
    (map-set user-friction-patterns
      { user: user }
      {
        total-friction-points: u1,
        total-occurrences: u1,
        average-severity: u0,
        last-session-time: stacks-block-height,
        resolution-rate: u0
      }
    )
  )
)

;; Update user pattern on occurrence
(define-private (update-user-pattern-on-occurrence (user principal))
  (let
    (
      (current-pattern (unwrap-panic (map-get? user-friction-patterns { user: user })))
    )
    (map-set user-friction-patterns
      { user: user }
      (merge current-pattern
        {
          total-occurrences: (+ (get total-occurrences current-pattern) u1),
          last-session-time: stacks-block-height
        }
      )
    )
  )
)

;; Update user resolution rate
(define-private (update-user-resolution-rate (user principal))
  (let
    (
      (current-pattern (unwrap-panic (map-get? user-friction-patterns { user: user })))
      (total-points (get total-friction-points current-pattern))
      (new-resolution-rate (if (> total-points u0)
        (/ (* (var-get total-resolutions) u100) total-points)
        u0
      ))
    )
    (map-set user-friction-patterns
      { user: user }
      (merge current-pattern { resolution-rate: new-resolution-rate })
    )
  )
)

