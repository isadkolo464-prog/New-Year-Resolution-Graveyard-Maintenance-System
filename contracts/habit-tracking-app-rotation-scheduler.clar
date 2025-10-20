;; Habit Tracking App Rotation Scheduler
;; Manages the cycling through 12 different habit trackers, each promising to be 'the one that sticks'

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u1))
(define-constant ERR_APP_NOT_FOUND (err u2))
(define-constant ERR_INVALID_SCHEDULE (err u3))
(define-constant ERR_ALREADY_REGISTERED (err u4))
(define-constant ERR_NO_APPS (err u5))
(define-constant ERR_INVALID_RATING (err u6))

;; Data structures
(define-map habit-apps
  { app-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    category: (string-ascii 30),
    subscription-cost: uint,
    promise-level: uint,  ;; 1-10 scale of how much it promises to change your life
    created-at: uint,
    is-active: bool
  }
)

(define-map user-schedules
  { user: principal }
  {
    current-app-id: uint,
    rotation-frequency: uint,  ;; in blocks
    last-rotation: uint,
    total-rotations: uint,
    preferred-categories: (list 5 (string-ascii 30))
  }
)

(define-map app-ratings
  { app-id: uint, user: principal }
  {
    effectiveness-rating: uint,  ;; 1-10
    ease-of-use: uint,          ;; 1-10
    promise-vs-reality: uint,    ;; 1-10 (how well it delivered on promises)
    abandonment-time: uint,      ;; blocks until abandoned
    would-recommend: bool,
    notes: (string-ascii 280)
  }
)

(define-map user-statistics
  { user: principal }
  {
    apps-tried: uint,
    total-abandonment-time: uint,
    best-performing-app: uint,
    worst-performing-app: uint,
    average-rating: uint,
    subscription-money-spent: uint
  }
)

;; Data variables
(define-data-var next-app-id uint u1)
(define-data-var total-registered-apps uint u0)

;; Helper functions
(define-private (is-valid-rating (rating uint))
  (and (>= rating u1) (<= rating u10))
)

(define-private (calculate-app-score (app-id uint))
  (let (
    (app-data (unwrap-panic (map-get? habit-apps { app-id: app-id })))
    (promise-level (get promise-level app-data))
    (subscription-cost (get subscription-cost app-data))
  )
    ;; Higher promise level and lower cost = higher score
    (+ (* promise-level u10) (/ u1000 (+ subscription-cost u1)))
  )
)

;; Public functions

;; Register a new habit tracking app
(define-public (register-app (name (string-ascii 50)) 
                           (description (string-ascii 200))
                           (category (string-ascii 30))
                           (subscription-cost uint)
                           (promise-level uint))
  (let (
    (app-id (var-get next-app-id))
  )
    (asserts! (and (>= promise-level u1) (<= promise-level u10)) ERR_INVALID_RATING)
    (asserts! (is-none (map-get? habit-apps { app-id: app-id })) ERR_ALREADY_REGISTERED)
    
    (map-set habit-apps
      { app-id: app-id }
      {
        name: name,
        description: description,
        category: category,
        subscription-cost: subscription-cost,
        promise-level: promise-level,
        created-at: stacks-block-height,
        is-active: true
      }
    )
    
    (var-set next-app-id (+ app-id u1))
    (var-set total-registered-apps (+ (var-get total-registered-apps) u1))
    
    (ok app-id)
  )
)

;; Set up user's rotation schedule
(define-public (setup-rotation-schedule (rotation-frequency uint)
                                      (preferred-categories (list 5 (string-ascii 30))))
  (let (
    (user tx-sender)
    (first-app-id u1)
  )
    (asserts! (> rotation-frequency u0) ERR_INVALID_SCHEDULE)
    (asserts! (> (var-get total-registered-apps) u0) ERR_NO_APPS)
    
    (map-set user-schedules
      { user: user }
      {
        current-app-id: first-app-id,
        rotation-frequency: rotation-frequency,
        last-rotation: stacks-block-height,
        total-rotations: u0,
        preferred-categories: preferred-categories
      }
    )
    
    (ok true)
  )
)

;; Rotate to the next app based on schedule
(define-public (rotate-app)
  (let (
    (user tx-sender)
    (schedule (unwrap! (map-get? user-schedules { user: user }) ERR_UNAUTHORIZED))
    (current-app (get current-app-id schedule))
    (last-rotation (get last-rotation schedule))
    (frequency (get rotation-frequency schedule))
    (next-app (+ current-app u1))
    (final-next-app (if (<= next-app (var-get next-app-id)) next-app u1))
  )
    ;; Check if enough time has passed since last rotation
    (asserts! (>= stacks-block-height (+ last-rotation frequency)) ERR_INVALID_SCHEDULE)
    
    ;; Update schedule with new app
    (map-set user-schedules
      { user: user }
      (merge schedule {
        current-app-id: final-next-app,
        last-rotation: stacks-block-height,
        total-rotations: (+ (get total-rotations schedule) u1)
      })
    )
    
    (ok final-next-app)
  )
)

;; Rate an app after trying it
(define-public (rate-app (app-id uint)
                        (effectiveness uint)
                        (ease-of-use uint) 
                        (promise-vs-reality uint)
                        (abandonment-time uint)
                        (would-recommend bool)
                        (notes (string-ascii 280)))
  (let (
    (user tx-sender)
  )
    (asserts! (is-some (map-get? habit-apps { app-id: app-id })) ERR_APP_NOT_FOUND)
    (asserts! (is-valid-rating effectiveness) ERR_INVALID_RATING)
    (asserts! (is-valid-rating ease-of-use) ERR_INVALID_RATING)
    (asserts! (is-valid-rating promise-vs-reality) ERR_INVALID_RATING)
    
    (map-set app-ratings
      { app-id: app-id, user: user }
      {
        effectiveness-rating: effectiveness,
        ease-of-use: ease-of-use,
        promise-vs-reality: promise-vs-reality,
        abandonment-time: abandonment-time,
        would-recommend: would-recommend,
        notes: notes
      }
    )
    
    ;; Update user statistics
    (update-user-stats user app-id effectiveness)
    
    (ok true)
  )
)

;; Update user statistics after rating
(define-private (update-user-stats (user principal) (app-id uint) (rating uint))
  (let (
    (current-stats (default-to
      {
        apps-tried: u0,
        total-abandonment-time: u0,
        best-performing-app: u0,
        worst-performing-app: u0,
        average-rating: u0,
        subscription-money-spent: u0
      }
      (map-get? user-statistics { user: user })
    ))
    (apps-tried (get apps-tried current-stats))
    (new-average (/ (+ (* (get average-rating current-stats) apps-tried) rating) (+ apps-tried u1)))
  )
    (map-set user-statistics
      { user: user }
      (merge current-stats {
        apps-tried: (+ apps-tried u1),
        average-rating: new-average,
        best-performing-app: (if (> rating (get average-rating current-stats)) app-id (get best-performing-app current-stats))
      })
    )
  )
)

;; Read-only functions

;; Get app details
(define-read-only (get-app (app-id uint))
  (map-get? habit-apps { app-id: app-id })
)

;; Get user's current schedule
(define-read-only (get-user-schedule (user principal))
  (map-get? user-schedules { user: user })
)

;; Get user's rating for an app
(define-read-only (get-app-rating (app-id uint) (user principal))
  (map-get? app-ratings { app-id: app-id, user: user })
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (map-get? user-statistics { user: user })
)

;; Get recommended next app based on user preferences and ratings
(define-read-only (get-recommended-app (user principal))
  (let (
    (schedule (map-get? user-schedules { user: user }))
  )
    (if (is-some schedule)
      (some (get current-app-id (unwrap-panic schedule)))
      none
    )
  )
)

;; Get total number of registered apps
(define-read-only (get-total-apps)
  (var-get total-registered-apps)
)

