;; warmup-sequencer.clar
;; Runs a 3-step ritual to prime focus
;; Manages customizable warmup sequences to accelerate flow entry

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-step (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-sequence-incomplete (err u205))
(define-constant err-sequence-not-started (err u206))
(define-constant err-invalid-sequence-length (err u207))
(define-constant err-step-already-completed (err u208))

;; Step constants
(define-constant step-one u1)
(define-constant step-two u2)
(define-constant step-three u3)
(define-constant total-steps u3)

;; Session states
(define-constant state-not-started u0)
(define-constant state-in-progress u1)
(define-constant state-completed u2)
(define-constant state-flow-active u3)

;; Data Variables
(define-data-var sequence-counter uint u0)
(define-data-var session-counter uint u0)
(define-data-var total-completed-sessions uint u0)
(define-data-var global-average-completion-time uint u0)

;; Data Maps
;; Sequence definitions
(define-map warmup-sequences
  { sequence-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    description: (string-ascii 500),
    step-one-title: (string-ascii 100),
    step-one-description: (string-ascii 300),
    step-two-title: (string-ascii 100),
    step-two-description: (string-ascii 300),
    step-three-title: (string-ascii 100),
    step-three-description: (string-ascii 300),
    created-at: uint,
    times-used: uint,
    average-completion-time: uint,
    success-rate: uint
  }
)

;; Active sessions
(define-map active-sessions
  { session-id: uint }
  {
    user: principal,
    sequence-id: uint,
    session-state: uint,
    step-one-completed: bool,
    step-two-completed: bool,
    step-three-completed: bool,
    started-at: uint,
    step-one-completed-at: uint,
    step-two-completed-at: uint,
    step-three-completed-at: uint,
    completed-at: uint,
    total-time: uint
  }
)

;; User session history
(define-map user-session-stats
  { user: principal }
  {
    total-sessions: uint,
    completed-sessions: uint,
    abandoned-sessions: uint,
    average-completion-time: uint,
    preferred-sequence-id: uint,
    last-session-time: uint,
    current-streak: uint
  }
)

;; Session outcomes for learning
(define-map session-outcomes
  { session-id: uint }
  {
    flow-achieved: bool,
    flow-duration: uint,
    productivity-score: uint,
    notes: (string-ascii 500)
  }
)

;; Sequence templates for quick start
(define-map sequence-templates
  { template-id: uint }
  {
    name: (string-ascii 50),
    category: (string-ascii 50),
    use-count: uint
  }
)

;; Read-only functions

;; Get sequence details
(define-read-only (get-sequence (sequence-id uint))
  (ok (map-get? warmup-sequences { sequence-id: sequence-id }))
)

;; Get active session
(define-read-only (get-active-session (session-id uint))
  (ok (map-get? active-sessions { session-id: session-id }))
)

;; Get user stats
(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-session-stats { user: user }))
)

;; Get session outcome
(define-read-only (get-session-outcome (session-id uint))
  (ok (map-get? session-outcomes { session-id: session-id }))
)

;; Get sequence counter
(define-read-only (get-sequence-counter)
  (ok (var-get sequence-counter))
)

;; Get session counter
(define-read-only (get-session-counter)
  (ok (var-get session-counter))
)

;; Get total completed sessions
(define-read-only (get-total-completed-sessions)
  (ok (var-get total-completed-sessions))
)

;; Check if step is valid
(define-read-only (is-valid-step (step uint))
  (and
    (>= step step-one)
    (<= step step-three)
  )
)

;; Check if session is complete
(define-read-only (is-session-complete (session-id uint))
  (match (map-get? active-sessions { session-id: session-id })
    session-data
      (ok (and
        (get step-one-completed session-data)
        (get step-two-completed session-data)
        (get step-three-completed session-data)
      ))
    (err err-not-found)
  )
)

;; Calculate session progress percentage
(define-read-only (get-session-progress (session-id uint))
  (match (map-get? active-sessions { session-id: session-id })
    session-data
      (let
        (
          (completed-steps (+ 
            (if (get step-one-completed session-data) u1 u0)
            (if (get step-two-completed session-data) u1 u0)
            (if (get step-three-completed session-data) u1 u0)
          ))
        )
        (ok (/ (* completed-steps u100) total-steps))
      )
    (err err-not-found)
  )
)

;; Public functions

;; Create a new warmup sequence
(define-public (create-sequence
    (name (string-ascii 100))
    (description (string-ascii 500))
    (step-one-title (string-ascii 100))
    (step-one-desc (string-ascii 300))
    (step-two-title (string-ascii 100))
    (step-two-desc (string-ascii 300))
    (step-three-title (string-ascii 100))
    (step-three-desc (string-ascii 300)))
  (let
    (
      (new-sequence-id (+ (var-get sequence-counter) u1))
    )
    ;; Create sequence
    (map-set warmup-sequences
      { sequence-id: new-sequence-id }
      {
        owner: tx-sender,
        name: name,
        description: description,
        step-one-title: step-one-title,
        step-one-description: step-one-desc,
        step-two-title: step-two-title,
        step-two-description: step-two-desc,
        step-three-title: step-three-title,
        step-three-description: step-three-desc,
        created-at: stacks-block-height,
        times-used: u0,
        average-completion-time: u0,
        success-rate: u0
      }
    )
    
    ;; Update counter
    (var-set sequence-counter new-sequence-id)
    
    (ok new-sequence-id)
  )
)

;; Start a warmup session
(define-public (start-warmup-session (sequence-id uint))
  (let
    (
      (sequence-data (unwrap! (map-get? warmup-sequences { sequence-id: sequence-id }) err-not-found))
      (new-session-id (+ (var-get session-counter) u1))
    )
    ;; Create session
    (map-set active-sessions
      { session-id: new-session-id }
      {
        user: tx-sender,
        sequence-id: sequence-id,
        session-state: state-in-progress,
        step-one-completed: false,
        step-two-completed: false,
        step-three-completed: false,
        started-at: stacks-block-height,
        step-one-completed-at: u0,
        step-two-completed-at: u0,
        step-three-completed-at: u0,
        completed-at: u0,
        total-time: u0
      }
    )
    
    ;; Update counter
    (var-set session-counter new-session-id)
    
    ;; Update sequence usage
    (map-set warmup-sequences
      { sequence-id: sequence-id }
      (merge sequence-data { times-used: (+ (get times-used sequence-data) u1) })
    )
    
    ;; Initialize or update user stats
    (update-user-stats-on-start tx-sender sequence-id)
    
    (ok new-session-id)
  )
)

;; Complete a step in the sequence
(define-public (complete-step (session-id uint) (step uint))
  (let
    (
      (session-data (unwrap! (map-get? active-sessions { session-id: session-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get user session-data) tx-sender) err-unauthorized)
    
    ;; Verify session is in progress
    (asserts! (is-eq (get session-state session-data) state-in-progress) err-sequence-not-started)
    
    ;; Verify step is valid
    (asserts! (is-valid-step step) err-invalid-step)
    
    ;; Update based on step
    (if (is-eq step step-one)
      (begin
        (asserts! (not (get step-one-completed session-data)) err-step-already-completed)
        (map-set active-sessions
          { session-id: session-id }
          (merge session-data
            {
              step-one-completed: true,
              step-one-completed-at: stacks-block-height
            }
          )
        )
        (ok true)
      )
      (if (is-eq step step-two)
        (begin
          (asserts! (not (get step-two-completed session-data)) err-step-already-completed)
          (map-set active-sessions
            { session-id: session-id }
            (merge session-data
              {
                step-two-completed: true,
                step-two-completed-at: stacks-block-height
              }
            )
          )
          (ok true)
        )
        (begin
          (asserts! (not (get step-three-completed session-data)) err-step-already-completed)
          (map-set active-sessions
            { session-id: session-id }
            (merge session-data
              {
                step-three-completed: true,
                step-three-completed-at: stacks-block-height
              }
            )
          )
          (ok true)
        )
      )
    )
  )
)

;; Finalize warmup session and enter flow state
(define-public (finalize-session (session-id uint))
  (let
    (
      (session-data (unwrap! (map-get? active-sessions { session-id: session-id }) err-not-found))
      (total-time (- stacks-block-height (get started-at session-data)))
    )
    ;; Verify ownership
    (asserts! (is-eq (get user session-data) tx-sender) err-unauthorized)
    
    ;; Verify all steps completed
    (asserts! (get step-one-completed session-data) err-sequence-incomplete)
    (asserts! (get step-two-completed session-data) err-sequence-incomplete)
    (asserts! (get step-three-completed session-data) err-sequence-incomplete)
    
    ;; Finalize session
    (map-set active-sessions
      { session-id: session-id }
      (merge session-data
        {
          session-state: state-flow-active,
          completed-at: stacks-block-height,
          total-time: total-time
        }
      )
    )
    
    ;; Update global stats
    (var-set total-completed-sessions (+ (var-get total-completed-sessions) u1))
    
    ;; Update user stats
    (update-user-stats-on-complete tx-sender total-time)
    
    ;; Update sequence stats
    (update-sequence-stats (get sequence-id session-data) total-time)
    
    (ok true)
  )
)

;; Record session outcome
(define-public (record-session-outcome
    (session-id uint)
    (flow-achieved bool)
    (flow-duration uint)
    (productivity-score uint)
    (notes (string-ascii 500)))
  (let
    (
      (session-data (unwrap! (map-get? active-sessions { session-id: session-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get user session-data) tx-sender) err-unauthorized)
    
    ;; Record outcome
    (map-set session-outcomes
      { session-id: session-id }
      {
        flow-achieved: flow-achieved,
        flow-duration: flow-duration,
        productivity-score: productivity-score,
        notes: notes
      }
    )
    
    (ok true)
  )
)

;; Update sequence details (owner only)
(define-public (update-sequence-description
    (sequence-id uint)
    (new-description (string-ascii 500)))
  (let
    (
      (sequence-data (unwrap! (map-get? warmup-sequences { sequence-id: sequence-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner sequence-data) tx-sender) err-unauthorized)
    
    ;; Update
    (map-set warmup-sequences
      { sequence-id: sequence-id }
      (merge sequence-data { description: new-description })
    )
    
    (ok true)
  )
)

;; Abandon current session
(define-public (abandon-session (session-id uint))
  (let
    (
      (session-data (unwrap! (map-get? active-sessions { session-id: session-id }) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get user session-data) tx-sender) err-unauthorized)
    
    ;; Mark as abandoned
    (map-set active-sessions
      { session-id: session-id }
      (merge session-data { session-state: state-not-started })
    )
    
    ;; Update user abandoned count
    (update-user-abandoned-count tx-sender)
    
    (ok true)
  )
)

;; Private functions

;; Update user stats on session start
(define-private (update-user-stats-on-start (user principal) (sequence-id uint))
  (match (map-get? user-session-stats { user: user })
    current-stats
      (map-set user-session-stats
        { user: user }
        (merge current-stats
          {
            total-sessions: (+ (get total-sessions current-stats) u1),
            last-session-time: stacks-block-height
          }
        )
      )
    (map-set user-session-stats
      { user: user }
      {
        total-sessions: u1,
        completed-sessions: u0,
        abandoned-sessions: u0,
        average-completion-time: u0,
        preferred-sequence-id: sequence-id,
        last-session-time: stacks-block-height,
        current-streak: u0
      }
    )
  )
)

;; Update user stats on session complete
(define-private (update-user-stats-on-complete (user principal) (completion-time uint))
  (let
    (
      (current-stats (unwrap-panic (map-get? user-session-stats { user: user })))
    )
    (map-set user-session-stats
      { user: user }
      (merge current-stats
        {
          completed-sessions: (+ (get completed-sessions current-stats) u1),
          current-streak: (+ (get current-streak current-stats) u1)
        }
      )
    )
  )
)

;; Update user abandoned count
(define-private (update-user-abandoned-count (user principal))
  (let
    (
      (current-stats (unwrap-panic (map-get? user-session-stats { user: user })))
    )
    (map-set user-session-stats
      { user: user }
      (merge current-stats
        {
          abandoned-sessions: (+ (get abandoned-sessions current-stats) u1),
          current-streak: u0
        }
      )
    )
  )
)

;; Update sequence statistics
(define-private (update-sequence-stats (sequence-id uint) (completion-time uint))
  (let
    (
      (sequence-data (unwrap-panic (map-get? warmup-sequences { sequence-id: sequence-id })))
      (times-used (get times-used sequence-data))
      (old-avg (get average-completion-time sequence-data))
      (new-avg (if (> times-used u0)
        (/ (+ (* old-avg (- times-used u1)) completion-time) times-used)
        completion-time
      ))
    )
    (map-set warmup-sequences
      { sequence-id: sequence-id }
      (merge sequence-data { average-completion-time: new-avg })
    )
  )
)

