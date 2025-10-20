;; Resolution Complexity Inflation Detector
;; Transforms simple goals like 'exercise more' into comprehensive 47-point wellness optimization protocols

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u1))
(define-constant ERR_RESOLUTION_NOT_FOUND (err u2))
(define-constant ERR_INVALID_INPUT (err u3))
(define-constant ERR_ALREADY_EXISTS (err u4))
(define-constant ERR_COMPLEXITY_OVERFLOW (err u5))
(define-constant ERR_INVALID_STATUS (err u6))

;; Resolution statuses
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_ABANDONED u2)
(define-constant STATUS_COMPLETED u3)
(define-constant STATUS_OVERLY_COMPLEX u4)

;; Complexity thresholds
(define-constant COMPLEXITY_SIMPLE u1)
(define-constant COMPLEXITY_MODERATE u25)
(define-constant COMPLEXITY_COMPLEX u50)
(define-constant COMPLEXITY_RIDICULOUS u100)

;; Data structures
(define-map resolutions
  { resolution-id: uint }
  {
    creator: principal,
    original-goal: (string-ascii 100),
    complexity-score: uint,
    total-requirements: uint,
    status: uint,
    created-at: uint,
    last-updated: uint,
    abandonment-date: (optional uint),
    success-probability: uint  ;; 1-100 percentage
  }
)

(define-map complexity-requirements
  { resolution-id: uint, requirement-id: uint }
  {
    description: (string-ascii 200),
    category: (string-ascii 50),
    difficulty-weight: uint,
    is-essential: bool,
    added-at: uint,
    completion-status: bool
  }
)

(define-map user-resolution-history
  { user: principal }
  {
    total-resolutions: uint,
    abandoned-resolutions: uint,
    completed-resolutions: uint,
    average-complexity: uint,
    complexity-inflation-rate: uint,  ;; how much complexity grows over time
    longest-resolution-duration: uint,
    simplification-attempts: uint
  }
)

(define-map complexity-warnings
  { resolution-id: uint }
  {
    warning-level: uint,  ;; 1-5 scale
    warning-message: (string-ascii 280),
    suggested-simplifications: (list 10 (string-ascii 100)),
    auto-generated: bool,
    acknowledged-by-user: bool
  }
)

(define-map post-mortem-reports
  { resolution-id: uint }
  {
    abandonment-reason: (string-ascii 200),
    days-survived: uint,
    complexity-at-abandonment: uint,
    user-insights: (string-ascii 500),
    lessons-learned: (list 5 (string-ascii 150)),
    would-try-again: bool,
    recommended-simplifications: (list 5 (string-ascii 150))
  }
)

;; Data variables
(define-data-var next-resolution-id uint u1)
(define-data-var next-requirement-id uint u1)
(define-data-var total-active-resolutions uint u0)
(define-data-var complexity-inflation-factor uint u2)  ;; multiplier for complexity growth

;; Helper functions
(define-private (calculate-complexity-score (requirements-count uint) (difficulty-sum uint))
  (+ (* requirements-count u2) difficulty-sum)
)

(define-private (predict-success-probability (complexity-score uint))
  (if (<= complexity-score COMPLEXITY_SIMPLE)
    u90
    (if (<= complexity-score COMPLEXITY_MODERATE)
      u65
      (if (<= complexity-score COMPLEXITY_COMPLEX)
        u35
        u5  ;; ridiculous complexity has very low success rate
      )
    )
  )
)

(define-private (generate-complexity-warning (complexity-score uint))
  (if (> complexity-score COMPLEXITY_RIDICULOUS)
    "DANGER: Your resolution has evolved into a multi-dimensional life optimization matrix. Consider simplifying before it achieves sentience."
    (if (> complexity-score COMPLEXITY_COMPLEX)
      "WARNING: Your simple goal has grown 47 sub-requirements. This is how resolutions die."
      (if (> complexity-score COMPLEXITY_MODERATE)
        "CAUTION: Complexity creep detected. Your resolution is getting complicated."
        "OK: Resolution complexity is manageable."
      )
    )
  )
)

;; Public functions

;; Create a new resolution from a simple goal
(define-public (create-resolution (original-goal (string-ascii 100)))
  (let (
    (resolution-id (var-get next-resolution-id))
    (creator tx-sender)
    (initial-complexity u1)
  )
    (asserts! (> (len original-goal) u0) ERR_INVALID_INPUT)
    
    (map-set resolutions
      { resolution-id: resolution-id }
      {
        creator: creator,
        original-goal: original-goal,
        complexity-score: initial-complexity,
        total-requirements: u0,
        status: STATUS_ACTIVE,
        created-at: stacks-block-height,
        last-updated: stacks-block-height,
        abandonment-date: none,
        success-probability: (predict-success-probability initial-complexity)
      }
    )
    
    ;; Update counters
    (var-set next-resolution-id (+ resolution-id u1))
    (var-set total-active-resolutions (+ (var-get total-active-resolutions) u1))
    
    ;; Update user history
    (update-user-history creator u1 u0)
    
    (ok resolution-id)
  )
)

;; Add complexity to a resolution (this is where inflation happens)
(define-public (add-complexity-requirement (resolution-id uint)
                                         (description (string-ascii 200))
                                         (category (string-ascii 50))
                                         (difficulty-weight uint)
                                         (is-essential bool))
  (let (
    (resolution (unwrap! (map-get? resolutions { resolution-id: resolution-id }) ERR_RESOLUTION_NOT_FOUND))
    (requirement-id (var-get next-requirement-id))
    (creator (get creator resolution))
    (current-complexity (get complexity-score resolution))
    (current-requirements (get total-requirements resolution))
  )
    (asserts! (is-eq tx-sender creator) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status resolution) STATUS_ACTIVE) ERR_INVALID_STATUS)
    (asserts! (and (>= difficulty-weight u1) (<= difficulty-weight u10)) ERR_INVALID_INPUT)
    
    ;; Add the requirement
    (map-set complexity-requirements
      { resolution-id: resolution-id, requirement-id: requirement-id }
      {
        description: description,
        category: category,
        difficulty-weight: difficulty-weight,
        is-essential: is-essential,
        added-at: stacks-block-height,
        completion-status: false
      }
    )
    
    ;; Calculate new complexity with inflation factor
    (let (
      (new-requirements (+ current-requirements u1))
      (base-complexity (calculate-complexity-score new-requirements (+ current-complexity difficulty-weight)))
      (inflated-complexity (* base-complexity (var-get complexity-inflation-factor)))
    )
      ;; Update resolution with new complexity
      (map-set resolutions
        { resolution-id: resolution-id }
        (merge resolution {
          complexity-score: inflated-complexity,
          total-requirements: new-requirements,
          last-updated: stacks-block-height,
          success-probability: (predict-success-probability inflated-complexity)
        })
      )
      
      ;; Generate warning if complexity is too high
      (if (> inflated-complexity COMPLEXITY_MODERATE)
        (map-set complexity-warnings
          { resolution-id: resolution-id }
          {
            warning-level: (if (> inflated-complexity COMPLEXITY_RIDICULOUS) u5 u3),
            warning-message: (generate-complexity-warning inflated-complexity),
            suggested-simplifications: (list "Remove non-essential requirements" "Focus on one aspect at a time" "Split into smaller goals"),
            auto-generated: true,
            acknowledged-by-user: false
          }
        )
        false
      )
      
      ;; Update requirement counter
      (var-set next-requirement-id (+ requirement-id u1))
      
      (ok requirement-id)
    )
  )
)

;; Abandon a resolution and create post-mortem
(define-public (abandon-resolution (resolution-id uint)
                                 (abandonment-reason (string-ascii 200))
                                 (user-insights (string-ascii 500))
                                 (lessons-learned (list 5 (string-ascii 150)))
                                 (would-try-again bool))
  (let (
    (resolution (unwrap! (map-get? resolutions { resolution-id: resolution-id }) ERR_RESOLUTION_NOT_FOUND))
    (creator (get creator resolution))
    (days-survived (- stacks-block-height (get created-at resolution)))
    (complexity-at-abandonment (get complexity-score resolution))
  )
    (asserts! (is-eq tx-sender creator) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status resolution) STATUS_ACTIVE) ERR_INVALID_STATUS)
    
    ;; Update resolution status
    (map-set resolutions
      { resolution-id: resolution-id }
      (merge resolution {
        status: STATUS_ABANDONED,
        last-updated: stacks-block-height,
        abandonment-date: (some stacks-block-height)
      })
    )
    
    ;; Create post-mortem report
    (map-set post-mortem-reports
      { resolution-id: resolution-id }
      {
        abandonment-reason: abandonment-reason,
        days-survived: days-survived,
        complexity-at-abandonment: complexity-at-abandonment,
        user-insights: user-insights,
        lessons-learned: lessons-learned,
        would-try-again: would-try-again,
        recommended-simplifications: (list "Start with single action" "Remove tracking requirements" "Focus on habits not metrics")
      }
    )
    
    ;; Update counters
    (var-set total-active-resolutions (- (var-get total-active-resolutions) u1))
    
    ;; Update user history
    (update-user-history creator u0 u1)
    
    (ok true)
  )
)

;; Attempt to simplify a resolution by removing requirements
(define-public (simplify-resolution (resolution-id uint) (requirements-to-remove (list 10 uint)))
  (let (
    (resolution (unwrap! (map-get? resolutions { resolution-id: resolution-id }) ERR_RESOLUTION_NOT_FOUND))
    (creator (get creator resolution))
  )
    (asserts! (is-eq tx-sender creator) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status resolution) STATUS_ACTIVE) ERR_INVALID_STATUS)
    
    ;; Remove specified requirements and recalculate complexity
    (let (
      (new-complexity (- (get complexity-score resolution) (* (len requirements-to-remove) u5)))
      (new-requirements (- (get total-requirements resolution) (len requirements-to-remove)))
    )
      (map-set resolutions
        { resolution-id: resolution-id }
        (merge resolution {
          complexity-score: new-complexity,
          total-requirements: new-requirements,
          last-updated: stacks-block-height,
          success-probability: (predict-success-probability new-complexity)
        })
      )
      
      ;; Update user simplification attempts
      (update-user-simplification-count creator)
      
      (ok new-complexity)
    )
  )
)

;; Private helper functions
(define-private (update-user-history (user principal) (new-resolutions uint) (abandoned-resolutions uint))
  (let (
    (current-history (default-to
      {
        total-resolutions: u0,
        abandoned-resolutions: u0,
        completed-resolutions: u0,
        average-complexity: u1,
        complexity-inflation-rate: u2,
        longest-resolution-duration: u0,
        simplification-attempts: u0
      }
      (map-get? user-resolution-history { user: user })
    ))
  )
    (map-set user-resolution-history
      { user: user }
      (merge current-history {
        total-resolutions: (+ (get total-resolutions current-history) new-resolutions),
        abandoned-resolutions: (+ (get abandoned-resolutions current-history) abandoned-resolutions)
      })
    )
  )
)

(define-private (update-user-simplification-count (user principal))
  (let (
    (current-history (unwrap-panic (map-get? user-resolution-history { user: user })))
  )
    (map-set user-resolution-history
      { user: user }
      (merge current-history {
        simplification-attempts: (+ (get simplification-attempts current-history) u1)
      })
    )
  )
)

;; Read-only functions

;; Get resolution details
(define-read-only (get-resolution (resolution-id uint))
  (map-get? resolutions { resolution-id: resolution-id })
)

;; Get complexity warning for resolution
(define-read-only (get-complexity-warning (resolution-id uint))
  (map-get? complexity-warnings { resolution-id: resolution-id })
)

;; Get post-mortem report
(define-read-only (get-post-mortem (resolution-id uint))
  (map-get? post-mortem-reports { resolution-id: resolution-id })
)

;; Get user's resolution history
(define-read-only (get-user-history (user principal))
  (map-get? user-resolution-history { user: user })
)

;; Get requirement details
(define-read-only (get-requirement (resolution-id uint) (requirement-id uint))
  (map-get? complexity-requirements { resolution-id: resolution-id, requirement-id: requirement-id })
)

;; Check if resolution is over-complicated
(define-read-only (is-overly-complex (resolution-id uint))
  (let (
    (resolution (map-get? resolutions { resolution-id: resolution-id }))
  )
    (if (is-some resolution)
      (> (get complexity-score (unwrap-panic resolution)) COMPLEXITY_COMPLEX)
      false
    )
  )
)

;; Get total active resolutions
(define-read-only (get-total-active-resolutions)
  (var-get total-active-resolutions)
)

