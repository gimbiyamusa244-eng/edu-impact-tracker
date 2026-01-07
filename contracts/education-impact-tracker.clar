;; Education Impact Tracker Smart Contract
;; A system for measuring and tracking community learning progress

;; Constants
(define-constant ERR-NOT-AUTHORIZED (err u1))
(define-constant ERR-COURSE-EXISTS (err u2))
(define-constant ERR-COURSE-NOT-FOUND (err u3))
(define-constant ERR-LEARNER-NOT-FOUND (err u4))
(define-constant ERR-ALREADY-ENROLLED (err u5))
(define-constant ERR-NOT-ENROLLED (err u6))
(define-constant ERR-INVALID-PROGRESS (err u7))
(define-constant ERR-COURSE-NOT-COMPLETED (err u8))
(define-constant ERR-ACHIEVEMENT-EXISTS (err u9))
(define-constant ERR-INVALID-INPUT (err u10))

;; Data Variables
(define-data-var course-counter uint u0)
(define-data-var learner-counter uint u0)
(define-data-var achievement-counter uint u0)
(define-data-var total-impact-score uint u0)

;; Data Maps

;; Course data structure
(define-map courses uint {
  title: (string-ascii 100),
  description: (string-ascii 500),
  creator: principal,
  milestones: uint,
  max-score: uint,
  created-at: uint,
  active: bool
})

;; Learner profiles
(define-map learners principal {
  id: uint,
  name: (string-ascii 50),
  registered-at: uint,
  total-score: uint,
  courses-completed: uint,
  achievements-earned: uint
})

;; Enrollment tracking
(define-map enrollments { learner: principal, course: uint } {
  enrolled-at: uint,
  current-milestone: uint,
  progress-score: uint,
  completed: bool,
  completed-at: (optional uint)
})

;; Achievement records
(define-map achievements uint {
  title: (string-ascii 100),
  description: (string-ascii 300),
  course: uint,
  learner: principal,
  earned-at: uint,
  score-value: uint
})

;; Course enrollment counts
(define-map course-stats uint {
  enrolled-count: uint,
  completed-count: uint,
  avg-progress: uint
})

;; Private Functions

(define-private (is-course-creator (course-id uint) (caller principal))
  (match (map-get? courses course-id)
    course (is-eq (get creator course) caller)
    false
  )
)

(define-private (update-learner-stats (learner principal) (score-increase uint) (completion bool))
  (match (map-get? learners learner)
    current-stats
    (map-set learners learner {
      id: (get id current-stats),
      name: (get name current-stats),
      registered-at: (get registered-at current-stats),
      total-score: (+ (get total-score current-stats) score-increase),
      courses-completed: (if completion 
                           (+ (get courses-completed current-stats) u1)
                           (get courses-completed current-stats)),
      achievements-earned: (get achievements-earned current-stats)
    })
    false
  )
)

(define-private (update-course-stats (course-id uint) (enrollment bool) (completion bool))
  (let ((current-stats (default-to { enrolled-count: u0, completed-count: u0, avg-progress: u0 }
                                   (map-get? course-stats course-id))))
    (map-set course-stats course-id {
      enrolled-count: (if enrollment 
                        (+ (get enrolled-count current-stats) u1)
                        (get enrolled-count current-stats)),
      completed-count: (if completion 
                         (+ (get completed-count current-stats) u1)
                         (get completed-count current-stats)),
      avg-progress: (get avg-progress current-stats)
    })
  )
)

;; Public Functions

;; Create a new course
(define-public (create-course (title (string-ascii 100)) 
                             (description (string-ascii 500))
                             (milestones uint)
                             (max-score uint))
  (let ((course-id (+ (var-get course-counter) u1)))
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> milestones u0) ERR-INVALID-INPUT)
    (asserts! (> max-score u0) ERR-INVALID-INPUT)
    
    (map-set courses course-id {
      title: title,
      description: description,
      creator: tx-sender,
      milestones: milestones,
      max-score: max-score,
      created-at: stacks-block-height,
      active: true
    })
    
    (var-set course-counter course-id)
    (ok course-id)
  )
)

;; Register as a learner
(define-public (register-learner (name (string-ascii 50)))
  (let ((learner-id (+ (var-get learner-counter) u1)))
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (is-none (map-get? learners tx-sender)) ERR-INVALID-INPUT)
    
    (map-set learners tx-sender {
      id: learner-id,
      name: name,
      registered-at: stacks-block-height,
      total-score: u0,
      courses-completed: u0,
      achievements-earned: u0
    })
    
    (var-set learner-counter learner-id)
    (ok learner-id)
  )
)

;; Enroll in a course
(define-public (enroll-in-course (course-id uint))
  (let ((course (unwrap! (map-get? courses course-id) ERR-COURSE-NOT-FOUND))
        (enrollment-key { learner: tx-sender, course: course-id }))
    
    (asserts! (is-some (map-get? learners tx-sender)) ERR-LEARNER-NOT-FOUND)
    (asserts! (get active course) ERR-COURSE-NOT-FOUND)
    (asserts! (is-none (map-get? enrollments enrollment-key)) ERR-ALREADY-ENROLLED)
    
    (map-set enrollments enrollment-key {
      enrolled-at: stacks-block-height,
      current-milestone: u0,
      progress-score: u0,
      completed: false,
      completed-at: none
    })
    
    (update-course-stats course-id true false)
    (ok true)
  )
)

;; Update learning progress
(define-public (update-progress (course-id uint) (milestone uint) (score uint))
  (let ((enrollment-key { learner: tx-sender, course: course-id })
        (course (unwrap! (map-get? courses course-id) ERR-COURSE-NOT-FOUND))
        (enrollment (unwrap! (map-get? enrollments enrollment-key) ERR-NOT-ENROLLED)))
    
    (asserts! (not (get completed enrollment)) ERR-COURSE-NOT-COMPLETED)
    (asserts! (<= milestone (get milestones course)) ERR-INVALID-PROGRESS)
    (asserts! (<= score (get max-score course)) ERR-INVALID-PROGRESS)
    (asserts! (> milestone (get current-milestone enrollment)) ERR-INVALID-PROGRESS)
    
    (map-set enrollments enrollment-key {
      enrolled-at: (get enrolled-at enrollment),
      current-milestone: milestone,
      progress-score: score,
      completed: (get completed enrollment),
      completed-at: (get completed-at enrollment)
    })
    
    (update-learner-stats tx-sender score false)
    (ok true)
  )
)

;; Complete a course
(define-public (complete-course (course-id uint))
  (let ((enrollment-key { learner: tx-sender, course: course-id })
        (course (unwrap! (map-get? courses course-id) ERR-COURSE-NOT-FOUND))
        (enrollment (unwrap! (map-get? enrollments enrollment-key) ERR-NOT-ENROLLED)))
    
    (asserts! (not (get completed enrollment)) ERR-COURSE-NOT-COMPLETED)
    (asserts! (>= (get current-milestone enrollment) (get milestones course)) ERR-INVALID-PROGRESS)
    
    (map-set enrollments enrollment-key {
      enrolled-at: (get enrolled-at enrollment),
      current-milestone: (get current-milestone enrollment),
      progress-score: (get progress-score enrollment),
      completed: true,
      completed-at: (some stacks-block-height)
    })
    
    (update-learner-stats tx-sender u100 true)
    (update-course-stats course-id false true)
    (var-set total-impact-score (+ (var-get total-impact-score) u100))
    (ok true)
  )
)

;; Award an achievement
(define-public (award-achievement (course-id uint)
                                 (learner principal)
                                 (title (string-ascii 100))
                                 (description (string-ascii 300))
                                 (score-value uint))
  (let ((achievement-id (+ (var-get achievement-counter) u1))
        (enrollment-key { learner: learner, course: course-id }))
    
    (asserts! (is-course-creator course-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? enrollments enrollment-key)) ERR-NOT-ENROLLED)
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    
    (map-set achievements achievement-id {
      title: title,
      description: description,
      course: course-id,
      learner: learner,
      earned-at: stacks-block-height,
      score-value: score-value
    })
    
    ;; Update learner achievement count
    (match (map-get? learners learner)
      learner-stats
      (map-set learners learner {
        id: (get id learner-stats),
        name: (get name learner-stats),
        registered-at: (get registered-at learner-stats),
        total-score: (+ (get total-score learner-stats) score-value),
        courses-completed: (get courses-completed learner-stats),
        achievements-earned: (+ (get achievements-earned learner-stats) u1)
      })
      false
    )
    
    (var-set achievement-counter achievement-id)
    (var-set total-impact-score (+ (var-get total-impact-score) score-value))
    (ok achievement-id)
  )
)

;; Read-Only Functions

;; Get course information
(define-read-only (get-course-info (course-id uint))
  (map-get? courses course-id)
)

;; Get learner information
(define-read-only (get-learner-info (learner principal))
  (map-get? learners learner)
)

;; Get enrollment progress
(define-read-only (get-progress (learner principal) (course-id uint))
  (map-get? enrollments { learner: learner, course: course-id })
)

;; Get achievement information
(define-read-only (get-achievement (achievement-id uint))
  (map-get? achievements achievement-id)
)

;; Get course statistics
(define-read-only (get-course-stats (course-id uint))
  (map-get? course-stats course-id)
)

;; Get total counters
(define-read-only (get-counters)
  {
    total-courses: (var-get course-counter),
    total-learners: (var-get learner-counter),
    total-achievements: (var-get achievement-counter)
  }
)

;; Get impact score
(define-read-only (get-impact-score)
  (var-get total-impact-score)
)

;; Check if learner is enrolled in course
(define-read-only (is-enrolled (learner principal) (course-id uint))
  (is-some (map-get? enrollments { learner: learner, course: course-id }))
)

;; Get learner's courses
(define-read-only (get-learner-course-progress (learner principal) (course-id uint))
  (match (map-get? enrollments { learner: learner, course: course-id })
    enrollment
    (some {
      progress-percentage: (if (> (get milestones (default-to { milestones: u1 } (get-course-info course-id))) u0)
                             (/ (* (get current-milestone enrollment) u100) 
                                (get milestones (default-to { milestones: u1 } (get-course-info course-id))))
                             u0),
      current-milestone: (get current-milestone enrollment),
      score: (get progress-score enrollment),
      completed: (get completed enrollment)
    })
    none
  )
)

;; title: education-impact-tracker
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

