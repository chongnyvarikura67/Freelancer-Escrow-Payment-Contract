(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-payment-not-due (err u107))
(define-constant err-dispute-period-ended (err u108))
(define-constant err-already-released (err u109))


(define-constant status-created u0)
(define-constant status-funded u1)
(define-constant status-work-submitted u2)
(define-constant status-approved u3)
(define-constant status-disputed u4)
(define-constant status-resolved u5)
(define-constant status-cancelled u6)

(define-constant dispute-period u144)

(define-constant milestone-status-pending u0)
(define-constant milestone-status-submitted u1)
(define-constant milestone-status-approved u2)

(define-constant auto-release-delay u1008)
(define-constant err-release-not-due (err u110))
(define-constant err-already-auto-released (err u111))
(define-constant status-auto-released u7)

(define-constant min-attestations-for-badge u3)
(define-constant skill-decay-blocks u5040)


(define-constant time-lock-minimum u144)
(define-constant err-time-lock-active (err u112))
(define-constant err-insufficient-signers (err u113))
(define-constant err-allocation-depleted (err u114))
(define-constant err-signature-exists (err u115))

(define-constant min-pool-stake u500000)
(define-constant insurance-coverage-ratio u50)
(define-constant err-insufficient-stake (err u116))
(define-constant err-already-insured (err u117))
(define-constant err-claim-not-eligible (err u118))
(define-constant min-dispute-duration u72)

(define-data-var next-project-id uint u1)
(define-data-var platform-fee-rate uint u250)

(define-map projects
  { project-id: uint }
  {
    client: principal,
    freelancer: principal,
    amount: uint,
    status: uint,
    created-at: uint,
    work-submitted-at: (optional uint),
    approved-at: (optional uint),
    dispute-started-at: (optional uint),
    description: (string-ascii 500),
    work-deliverable: (optional (string-ascii 1000))
  }
)

(define-map project-payments
  { project-id: uint }
  {
    total-deposited: uint,
    freelancer-released: uint,
    client-refunded: uint,
    platform-fee-collected: uint
  }
)

(define-map disputes
  { project-id: uint }
  {
    initiated-by: principal,
    reason: (string-ascii 500),
    arbitrator: (optional principal),
    resolution: (optional (string-ascii 500)),
    resolved-at: (optional uint)
  }
)

(define-map user-reputation
  { user: principal }
  {
    completed-projects: uint,
    total-disputes: uint,
    disputes-won: uint,
    rating-sum: uint,
    rating-count: uint
  }
)

(define-read-only (get-project (project-id uint))
  (map-get? projects { project-id: project-id })
)

(define-read-only (get-project-payment (project-id uint))
  (map-get? project-payments { project-id: project-id })
)

(define-read-only (get-dispute (project-id uint))
  (map-get? disputes { project-id: project-id })
)

(define-read-only (get-user-reputation (user principal))
  (default-to
    { completed-projects: u0, total-disputes: u0, disputes-won: u0, rating-sum: u0, rating-count: u0 }
    (map-get? user-reputation { user: user })
  )
)

(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

(define-read-only (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-rate)) u10000)
)

(define-read-only (get-next-project-id)
  (var-get next-project-id)
)

(define-public (create-project (freelancer principal) (amount uint) (description (string-ascii 500)))
  (let
    (
      (project-id (var-get next-project-id))
      (current-block stacks-block-height)
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (not (is-eq tx-sender freelancer)) err-unauthorized)
    
    (map-set projects
      { project-id: project-id }
      {
        client: tx-sender,
        freelancer: freelancer,
        amount: amount,
        status: status-created,
        created-at: current-block,
        work-submitted-at: none,
        approved-at: none,
        dispute-started-at: none,
        description: description,
        work-deliverable: none
      }
    )
    
    (map-set project-payments
      { project-id: project-id }
      {
        total-deposited: u0,
        freelancer-released: u0,
        client-refunded: u0,
        platform-fee-collected: u0
      }
    )
    
    (var-set next-project-id (+ project-id u1))
    (ok project-id)
  )
)

(define-public (fund-project (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (payment (unwrap! (get-project-payment project-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-created) err-invalid-status)
    (asserts! (is-eq (get total-deposited payment) u0) err-already-exists)
    
    (try! (stx-transfer? (get amount project) tx-sender (as-contract tx-sender)))
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-funded })
    )
    
    (map-set project-payments
      { project-id: project-id }
      (merge payment { total-deposited: (get amount project) })
    )
    
    (ok true)
  )
)

(define-public (submit-work (project-id uint) (deliverable (string-ascii 1000)))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get freelancer project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-funded) err-invalid-status)
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        status: status-work-submitted,
        work-submitted-at: (some current-block),
        work-deliverable: (some deliverable)
      })
    )
    
    (ok true)
  )
)

(define-public (approve-work (project-id uint) (rating uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (payment (unwrap! (get-project-payment project-id) err-not-found))
      (current-block stacks-block-height)
      (platform-fee (calculate-platform-fee (get amount project)))
      (freelancer-amount (- (get amount project) platform-fee))
    )
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-work-submitted) err-invalid-status)
    (asserts! (<= rating u5) err-invalid-amount)
    (asserts! (>= rating u1) err-invalid-amount)
    
    (try! (as-contract (stx-transfer? freelancer-amount tx-sender (get freelancer project))))
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        status: status-approved,
        approved-at: (some current-block)
      })
    )
    
    (map-set project-payments
      { project-id: project-id }
      (merge payment {
        freelancer-released: freelancer-amount,
        platform-fee-collected: platform-fee
      })
    )
    
    (update-user-reputation (get freelancer project) true rating)
    (ok true)
  )
)

(define-public (initiate-dispute (project-id uint) (reason (string-ascii 500)))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (or (is-eq tx-sender (get client project)) (is-eq tx-sender (get freelancer project))) err-unauthorized)
    (asserts! (is-eq (get status project) status-work-submitted) err-invalid-status)
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        status: status-disputed,
        dispute-started-at: (some current-block)
      })
    )
    
    (map-set disputes
      { project-id: project-id }
      {
        initiated-by: tx-sender,
        reason: reason,
        arbitrator: none,
        resolution: none,
        resolved-at: none
      }
    )
    
    (ok true)
  )
)

(define-public (resolve-dispute (project-id uint) (favor-freelancer bool) (resolution (string-ascii 500)))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (payment (unwrap! (get-project-payment project-id) err-not-found))
      (dispute (unwrap! (get-dispute project-id) err-not-found))
      (current-block stacks-block-height)
      (platform-fee (calculate-platform-fee (get amount project)))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status project) status-disputed) err-invalid-status)
    
    (if favor-freelancer
      (let ((freelancer-amount (- (get amount project) platform-fee)))
        (try! (as-contract (stx-transfer? freelancer-amount tx-sender (get freelancer project))))
        (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
        (map-set project-payments
          { project-id: project-id }
          (merge payment {
            freelancer-released: freelancer-amount,
            platform-fee-collected: platform-fee
          })
        )
        (update-user-reputation (get freelancer project) true u3)
      )
      (begin
        (try! (as-contract (stx-transfer? (get amount project) tx-sender (get client project))))
        (map-set project-payments
          { project-id: project-id }
          (merge payment { client-refunded: (get amount project) })
        )
        (update-user-reputation (get freelancer project) false u1)
      )
    )
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-resolved })
    )
    
    (map-set disputes
      { project-id: project-id }
      (merge dispute {
        arbitrator: (some tx-sender),
        resolution: (some resolution),
        resolved-at: (some current-block)
      })
    )
    
    (ok favor-freelancer)
  )
)

(define-public (cancel-project (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (payment (unwrap! (get-project-payment project-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    (asserts! (or (is-eq (get status project) status-created) (is-eq (get status project) status-funded)) err-invalid-status)
    
    (if (> (get total-deposited payment) u0)
      (begin
        (try! (as-contract (stx-transfer? (get total-deposited payment) tx-sender (get client project))))
        (map-set project-payments
          { project-id: project-id }
          (merge payment { client-refunded: (get total-deposited payment) })
        )
      )
      true
    )
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-cancelled })
    )
    
    (ok true)
  )
)

(define-public (set-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rate u1000) err-invalid-amount)
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

(define-private (update-user-reputation (user principal) (project-completed bool) (rating uint))
  (let
    (
      (current-rep (get-user-reputation user))
    )
    (map-set user-reputation
      { user: user }
      {
        completed-projects: (if project-completed (+ (get completed-projects current-rep) u1) (get completed-projects current-rep)),
        total-disputes: (get total-disputes current-rep),
        disputes-won: (get disputes-won current-rep),
        rating-sum: (+ (get rating-sum current-rep) rating),
        rating-count: (+ (get rating-count current-rep) u1)
      }
    )
  )
)

(define-read-only (get-user-average-rating (user principal))
  (let
    (
      (rep (get-user-reputation user))
    )
    (if (> (get rating-count rep) u0)
      (/ (get rating-sum rep) (get rating-count rep))
      u0
    )
  )
)

(define-map project-milestones
  { project-id: uint, milestone-id: uint }
  {
    description: (string-ascii 300),
    amount: uint,
    status: uint,
    submitted-at: (optional uint),
    approved-at: (optional uint),
    deliverable: (optional (string-ascii 500))
  }
)

(define-map milestone-counters
  { project-id: uint }
  { total-milestones: uint, completed-milestones: uint }
)



(define-read-only (get-milestone (project-id uint) (milestone-id uint))
  (map-get? project-milestones { project-id: project-id, milestone-id: milestone-id })
)

(define-read-only (get-milestone-counter (project-id uint))
  (default-to { total-milestones: u0, completed-milestones: u0 }
    (map-get? milestone-counters { project-id: project-id })
  )
)

(define-public (add-milestone (project-id uint) (description (string-ascii 300)) (amount uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (counter (get-milestone-counter project-id))
      (milestone-id (+ (get total-milestones counter) u1))
    )
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-created) err-invalid-status)
    (asserts! (> amount u0) err-invalid-amount)
    
    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      {
        description: description,
        amount: amount,
        status: milestone-status-pending,
        submitted-at: none,
        approved-at: none,
        deliverable: none
      }
    )
    
    (map-set milestone-counters
      { project-id: project-id }
      { total-milestones: milestone-id, completed-milestones: (get completed-milestones counter) }
    )
    
    (ok milestone-id)
  )
)

(define-public (submit-milestone (project-id uint) (milestone-id uint) (deliverable (string-ascii 500)))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (milestone (unwrap! (get-milestone project-id milestone-id) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get freelancer project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-funded) err-invalid-status)
    (asserts! (is-eq (get status milestone) milestone-status-pending) err-invalid-status)
    
    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      (merge milestone {
        status: milestone-status-submitted,
        submitted-at: (some current-block),
        deliverable: (some deliverable)
      })
    )
    
    (ok true)
  )
)

(define-public (approve-milestone (project-id uint) (milestone-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (milestone (unwrap! (get-milestone project-id milestone-id) err-not-found))
      (counter (get-milestone-counter project-id))
      (current-block stacks-block-height)
      (platform-fee (calculate-platform-fee (get amount milestone)))
      (freelancer-amount (- (get amount milestone) platform-fee))
    )
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-funded) err-invalid-status)
    (asserts! (is-eq (get status milestone) milestone-status-submitted) err-invalid-status)
    
    (try! (as-contract (stx-transfer? freelancer-amount tx-sender (get freelancer project))))
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    
    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      (merge milestone {
        status: milestone-status-approved,
        approved-at: (some current-block)
      })
    )
    
    (map-set milestone-counters
      { project-id: project-id }
      (merge counter { completed-milestones: (+ (get completed-milestones counter) u1) })
    )
    
    (ok true)
  )
)


(define-map project-auto-release
  { project-id: uint }
  {
    auto-release-due-at: (optional uint),
    auto-released-at: (optional uint),
    auto-release-enabled: bool
  }
)

(define-read-only (get-auto-release-info (project-id uint))
  (default-to
    { auto-release-due-at: none, auto-released-at: none, auto-release-enabled: false }
    (map-get? project-auto-release { project-id: project-id })
  )
)

(define-read-only (is-auto-release-due (project-id uint))
  (let
    (
      (auto-info (get-auto-release-info project-id))
      (current-block stacks-block-height)
    )
    (match (get auto-release-due-at auto-info)
      due-block (and (get auto-release-enabled auto-info) (>= current-block due-block))
      false
    )
  )
)

(define-public (enable-auto-release (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (current-auto-info (get-auto-release-info project-id))
    )
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-funded) err-invalid-status)
    
    (map-set project-auto-release
      { project-id: project-id }
      (merge current-auto-info { auto-release-enabled: true })
    )
    
    (ok true)
  )
)

(define-public (trigger-auto-release-deadline (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (auto-info (get-auto-release-info project-id))
      (current-block stacks-block-height)
      (due-block (+ current-block auto-release-delay))
    )
    (asserts! (is-eq tx-sender (get freelancer project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-work-submitted) err-invalid-status)
    (asserts! (get auto-release-enabled auto-info) err-invalid-status)
    
    (map-set project-auto-release
      { project-id: project-id }
      (merge auto-info { auto-release-due-at: (some due-block) })
    )
    
    (ok due-block)
  )
)

(define-public (claim-auto-release (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (payment (unwrap! (get-project-payment project-id) err-not-found))
      (auto-info (get-auto-release-info project-id))
      (current-block stacks-block-height)
      (platform-fee (calculate-platform-fee (get amount project)))
      (freelancer-amount (- (get amount project) platform-fee))
    )
    (asserts! (is-eq tx-sender (get freelancer project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-work-submitted) err-invalid-status)
    (asserts! (is-auto-release-due project-id) err-release-not-due)
    (asserts! (is-none (get auto-released-at auto-info)) err-already-auto-released)
    
    (try! (as-contract (stx-transfer? freelancer-amount tx-sender (get freelancer project))))
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-auto-released })
    )
    
    (map-set project-payments
      { project-id: project-id }
      (merge payment {
        freelancer-released: freelancer-amount,
        platform-fee-collected: platform-fee
      })
    )
    
    (map-set project-auto-release
      { project-id: project-id }
      (merge auto-info { auto-released-at: (some current-block) })
    )
    
    (update-user-reputation (get freelancer project) true u3)
    (ok true)
  )
)


(define-map user-skills
  { user: principal, skill: (string-ascii 50) }
  {
    level: uint,
    total-attestations: uint,
    last-updated-at: uint,
    verified-projects: uint,
    badge-earned: bool
  }
)

(define-map skill-attestations
  { attestor: principal, attestee: principal, skill: (string-ascii 50) }
  {
    confidence-score: uint,
    attested-at: uint,
    project-context: (optional uint)
  }
)

(define-map verified-attestors
  { user: principal }
  { verification-score: uint, total-attestations-given: uint }
)

(define-read-only (get-user-skill (user principal) (skill (string-ascii 50)))
  (default-to
    { level: u0, total-attestations: u0, last-updated-at: u0, verified-projects: u0, badge-earned: false }
    (map-get? user-skills { user: user, skill: skill })
  )
)

(define-read-only (get-skill-attestation (attestor principal) (attestee principal) (skill (string-ascii 50)))
  (map-get? skill-attestations { attestor: attestor, attestee: attestee, skill: skill })
)

(define-read-only (get-attestor-status (user principal))
  (default-to
    { verification-score: u0, total-attestations-given: u0 }
    (map-get? verified-attestors { user: user })
  )
)

(define-read-only (can-attest-skill (attestor principal))
  (let ((status (get-attestor-status attestor)))
    (>= (get verification-score status) u10)
  )
)

(define-read-only (calculate-skill-level (attestations uint) (verified-projects uint))
  (+ (/ attestations u2) (* verified-projects u3))
)

(define-public (attest-skill (attestee principal) (skill (string-ascii 50)) (confidence uint) (project-id (optional uint)))
  (let
    (
      (current-skill (get-user-skill attestee skill))
      (current-block stacks-block-height)
      (attestor-status (get-attestor-status tx-sender))
    )
    (asserts! (can-attest-skill tx-sender) err-unauthorized)
    (asserts! (not (is-eq tx-sender attestee)) err-unauthorized)
    (asserts! (and (>= confidence u1) (<= confidence u5)) err-invalid-amount)
    (asserts! (is-none (get-skill-attestation tx-sender attestee skill)) err-already-exists)
    
    (map-set skill-attestations
      { attestor: tx-sender, attestee: attestee, skill: skill }
      {
        confidence-score: confidence,
        attested-at: current-block,
        project-context: project-id
      }
    )
    
    (let ((new-attestations (+ (get total-attestations current-skill) u1)))
      (map-set user-skills
        { user: attestee, skill: skill }
        {
          level: (calculate-skill-level new-attestations (get verified-projects current-skill)),
          total-attestations: new-attestations,
          last-updated-at: current-block,
          verified-projects: (get verified-projects current-skill),
          badge-earned: (>= new-attestations min-attestations-for-badge)
        }
      )
    )
    
    (map-set verified-attestors
      { user: tx-sender }
      {
        verification-score: (get verification-score attestor-status),
        total-attestations-given: (+ (get total-attestations-given attestor-status) u1)
      }
    )
    
    (ok true)
  )
)

(define-public (earn-skill-badge (project-id uint) (skill (string-ascii 50)))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (current-skill (get-user-skill tx-sender skill))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get freelancer project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-approved) err-invalid-status)
    (asserts! (>= (get total-attestations current-skill) min-attestations-for-badge) err-unauthorized)
    
    (let ((new-verified-projects (+ (get verified-projects current-skill) u1)))
      (map-set user-skills
        { user: tx-sender, skill: skill }
        (merge current-skill {
          verified-projects: new-verified-projects,
          level: (calculate-skill-level (get total-attestations current-skill) new-verified-projects),
          last-updated-at: current-block,
          badge-earned: true
        })
      )
    )
    
    (map-set verified-attestors
      { user: tx-sender }
      (let ((current-status (get-attestor-status tx-sender)))
        {
          verification-score: (+ (get verification-score current-status) u5),
          total-attestations-given: (get total-attestations-given current-status)
        }
      )
    )
    
    (ok true)
  )
)


(define-map budget-allocations
  { allocation-id: uint }
  {
    client: principal,
    total-budget: uint,
    remaining-budget: uint,
    unlock-timestamp: uint,
    required-signatures: uint,
    current-signatures: uint,
    is-active: bool,
    created-at: uint
  }
)

(define-map allocation-signers
  { allocation-id: uint, signer: principal }
  { has-signed: bool, signed-at: (optional uint) }
)

(define-data-var next-allocation-id uint u1)

(define-read-only (get-budget-allocation (allocation-id uint))
  (map-get? budget-allocations { allocation-id: allocation-id })
)

(define-read-only (get-signer-status (allocation-id uint) (signer principal))
  (default-to
    { has-signed: false, signed-at: none }
    (map-get? allocation-signers { allocation-id: allocation-id, signer: signer })
  )
)

(define-read-only (is-allocation-unlocked (allocation-id uint))
  (match (get-budget-allocation allocation-id)
    allocation (>= stacks-block-height (get unlock-timestamp allocation))
    false
  )
)

(define-public (create-time-locked-allocation (budget uint) (lock-duration uint) (required-sigs uint))
  (let
    (
      (allocation-id (var-get next-allocation-id))
      (unlock-block (+ stacks-block-height lock-duration))
    )
    (asserts! (> budget u0) err-invalid-amount)
    (asserts! (>= lock-duration time-lock-minimum) err-invalid-amount)
    (asserts! (> required-sigs u0) err-invalid-amount)
    
    (map-set budget-allocations
      { allocation-id: allocation-id }
      {
        client: tx-sender,
        total-budget: budget,
        remaining-budget: budget,
        unlock-timestamp: unlock-block,
        required-signatures: required-sigs,
        current-signatures: u0,
        is-active: true,
        created-at: stacks-block-height
      }
    )
    
    (var-set next-allocation-id (+ allocation-id u1))
    (ok allocation-id)
  )
)

(define-public (authorize-allocation-signature (allocation-id uint) (signer principal))
  (let
    (
      (allocation (unwrap! (get-budget-allocation allocation-id) err-not-found))
      (signer-status (get-signer-status allocation-id signer))
    )
    (asserts! (is-eq tx-sender (get client allocation)) err-unauthorized)
    (asserts! (get is-active allocation) err-invalid-status)
    (asserts! (not (get has-signed signer-status)) err-signature-exists)
    
    (map-set allocation-signers
      { allocation-id: allocation-id, signer: signer }
      { has-signed: true, signed-at: (some stacks-block-height) }
    )
    
    (map-set budget-allocations
      { allocation-id: allocation-id }
      (merge allocation { current-signatures: (+ (get current-signatures allocation) u1) })
    )
    
    (ok true)
  )
)

(define-public (claim-time-locked-funds (allocation-id uint) (claim-amount uint))
  (let
    (
      (allocation (unwrap! (get-budget-allocation allocation-id) err-not-found))
      (signer-status (get-signer-status allocation-id tx-sender))
    )
    (asserts! (get has-signed signer-status) err-unauthorized)
    (asserts! (is-allocation-unlocked allocation-id) err-time-lock-active)
    (asserts! (>= (get current-signatures allocation) (get required-signatures allocation)) err-insufficient-signers)
    (asserts! (<= claim-amount (get remaining-budget allocation)) err-allocation-depleted)
    (asserts! (get is-active allocation) err-invalid-status)
    
    (map-set budget-allocations
      { allocation-id: allocation-id }
      (merge allocation {
        remaining-budget: (- (get remaining-budget allocation) claim-amount),
        is-active: (> (- (get remaining-budget allocation) claim-amount) u0)
      })
    )
    
    (ok claim-amount)
  )
)

(define-map insurance-pool-members
  { member: principal }
  { stake-amount: uint, joined-at: uint, claims-filed: uint, claims-approved: uint }
)

(define-map project-insurance
  { project-id: uint }
  { premium-paid: uint, insured-amount: uint, is-insured: bool, pool-contribution: uint }
)

(define-data-var total-pool-stake uint u0)
(define-data-var total-pool-reserves uint u0)

(define-read-only (get-pool-member (member principal))
  (map-get? insurance-pool-members { member: member })
)

(define-read-only (get-project-insurance (project-id uint))
  (default-to
    { premium-paid: u0, insured-amount: u0, is-insured: false, pool-contribution: u0 }
    (map-get? project-insurance { project-id: project-id })
  )
)

(define-read-only (calculate-insurance-premium (amount uint) (user principal))
  (let
    (
      (base-premium (/ (* amount u200) u10000))
      (user-rep (get-user-reputation user))
      (reputation-discount (if (> (get completed-projects user-rep) u5) u50 u0))
    )
    (- base-premium (/ (* base-premium reputation-discount) u100))
  )
)

(define-read-only (get-pool-health)
  { total-stake: (var-get total-pool-stake), total-reserves: (var-get total-pool-reserves) }
)

(define-public (join-insurance-pool (stake-amount uint))
  (let ((current-member (get-pool-member tx-sender)))
    (asserts! (>= stake-amount min-pool-stake) err-insufficient-stake)
    (asserts! (is-none current-member) err-already-exists)
    
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    
    (map-set insurance-pool-members
      { member: tx-sender }
      { stake-amount: stake-amount, joined-at: stacks-block-height, claims-filed: u0, claims-approved: u0 }
    )
    
    (var-set total-pool-stake (+ (var-get total-pool-stake) stake-amount))
    (ok true)
  )
)

(define-public (insure-project (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (premium (calculate-insurance-premium (get amount project) tx-sender))
      (coverage (/ (* (get amount project) insurance-coverage-ratio) u100))
    )
    (asserts! (is-eq tx-sender (get freelancer project)) err-unauthorized)
    (asserts! (is-eq (get status project) status-funded) err-invalid-status)
    (asserts! (not (get is-insured (get-project-insurance project-id))) err-already-insured)
    
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    (map-set project-insurance
      { project-id: project-id }
      { premium-paid: premium, insured-amount: coverage, is-insured: true, pool-contribution: premium }
    )
    
    (var-set total-pool-reserves (+ (var-get total-pool-reserves) premium))
    (ok coverage)
  )
)

(define-public (claim-insurance-payout (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (insurance (get-project-insurance project-id))
      (dispute-block (unwrap! (get dispute-started-at project) err-claim-not-eligible))
      (elapsed-blocks (- stacks-block-height dispute-block))
    )
    (asserts! (is-eq tx-sender (get freelancer project)) err-unauthorized)
    (asserts! (get is-insured insurance) err-claim-not-eligible)
    (asserts! (is-eq (get status project) status-disputed) err-invalid-status)
    (asserts! (>= elapsed-blocks min-dispute-duration) err-claim-not-eligible)
    
    (try! (as-contract (stx-transfer? (get insured-amount insurance) tx-sender (get freelancer project))))
    
    (map-set project-insurance
      { project-id: project-id }
      (merge insurance { is-insured: false })
    )
    
    (ok (get insured-amount insurance))
  )
)