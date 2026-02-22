;; title: JuryChain
;; version: 1.0.0
;; summary: Jury assembly infrastructure with verdict recording and immutable legal proceeding documentation
;; description: Decentralized jury management system enabling transparent jury assembly, deliberation,
;;              verdict recording, and immutable legal proceeding documentation on the Stacks blockchain.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-CASE-NOT-FOUND (err u101))
(define-constant ERR-JUROR-NOT-FOUND (err u104))
(define-constant ERR-JUROR-ALREADY-REGISTERED (err u105))
(define-constant ERR-JUROR-NOT-ACTIVE (err u106))
(define-constant ERR-JUROR-ALREADY-ON-PANEL (err u107))
(define-constant ERR-JUROR-NOT-ON-PANEL (err u108))
(define-constant ERR-PANEL-FULL (err u109))
(define-constant ERR-VERDICT-ALREADY-RECORDED (err u110))
(define-constant ERR-INSUFFICIENT-JURY (err u111))
(define-constant ERR-ALREADY-VOTED (err u112))
(define-constant ERR-PROCEEDING-NOT-FOUND (err u113))
(define-constant ERR-INVALID-STATUS (err u114))
(define-constant ERR-CASE-CLOSED (err u115))

;; Case status codes
(define-constant STATUS-OPEN u1)
(define-constant STATUS-JURY-SELECTED u2)
(define-constant STATUS-DELIBERATING u3)
(define-constant STATUS-VERDICT-RENDERED u4)
(define-constant STATUS-CLOSED u5)

;; Verdict type codes
(define-constant VERDICT-GUILTY u1)
(define-constant VERDICT-NOT-GUILTY u2)
(define-constant VERDICT-HUNG-JURY u3)
(define-constant VERDICT-MISTRIAL u4)

;; Jury size constraints
(define-constant MIN-JURORS u6)
(define-constant MAX-JURORS u12)

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var case-id-counter uint u0)
(define-data-var proceeding-id-counter uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Legal cases registry
(define-map cases
  { case-id: uint }
  {
    title:       (string-ascii 100),
    description: (string-ascii 500),
    plaintiff:   principal,
    defendant:   principal,
    judge:       principal,
    status:      uint,
    created-at:  uint,
    updated-at:  uint,
    juror-count: uint
  }
)

;; Registered juror profiles
(define-map jurors
  { juror: principal }
  {
    name:          (string-ascii 100),
    is-active:     bool,
    cases-served:  uint,
    registered-at: uint
  }
)

;; Jury panel membership per case - tracks votes per juror
(define-map jury-panels
  { case-id: uint, juror: principal }
  {
    added-at:  uint,
    has-voted: bool,
    vote:      uint    ;; 0 = not yet voted | 1 = guilty | 2 = not-guilty
  }
)

;; Ordered index of jurors in each panel for enumeration
(define-map panel-jurors
  { case-id: uint, index: uint }
  { juror: principal }
)

;; Immutable verdict records - written once via map-insert
(define-map verdicts
  { case-id: uint }
  {
    verdict:        uint,
    guilty-votes:   uint,
    not-guilty-votes: uint,
    recorded-at:    uint,
    recorded-by:    principal,
    notes:          (string-ascii 500)
  }
)

;; Immutable legal proceeding documents - written once via map-insert
(define-map proceedings
  { proceeding-id: uint }
  {
    case-id:         uint,
    proceeding-type: (string-ascii 50),
    title:           (string-ascii 100),
    document-hash:   (buff 32),
    submitted-by:    principal,
    submitted-at:    uint,
    is-sealed:       bool
  }
)

;; Count of proceeding documents per case
(define-map case-proceedings-count
  { case-id: uint }
  { count: uint }
)

;; Active case assignment per juror
(define-map juror-current-case
  { juror: principal }
  { case-id: uint }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-case-judge (case-id uint))
  (match (map-get? cases { case-id: case-id })
    case-data (is-eq tx-sender (get judge case-data))
    false
  )
)

(define-private (is-juror-on-panel (case-id uint) (juror principal))
  (is-some (map-get? jury-panels { case-id: case-id, juror: juror }))
)

(define-private (next-case-id)
  (let ((next-id (+ (var-get case-id-counter) u1)))
    (var-set case-id-counter next-id)
    next-id
  )
)

(define-private (next-proceeding-id)
  (let ((next-id (+ (var-get proceeding-id-counter) u1)))
    (var-set proceeding-id-counter next-id)
    next-id
  )
)

;; ============================================================
;; JUROR MANAGEMENT
;; ============================================================

;; Register the caller as an active juror
(define-public (register-juror (name (string-ascii 100)))
  (begin
    (asserts! (is-none (map-get? jurors { juror: tx-sender })) ERR-JUROR-ALREADY-REGISTERED)
    (map-set jurors
      { juror: tx-sender }
      {
        name:          name,
        is-active:     true,
        cases-served:  u0,
        registered-at: stacks-block-height
      }
    )
    (ok tx-sender)
  )
)

;; Admin: deactivate a juror (prevents future panel assignments)
(define-public (deactivate-juror (juror principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? jurors { juror: juror })
      juror-data
        (begin
          (map-set jurors { juror: juror }
            (merge juror-data { is-active: false })
          )
          (ok true)
        )
      ERR-JUROR-NOT-FOUND
    )
  )
)

;; Admin: reactivate a previously deactivated juror
(define-public (reactivate-juror (juror principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? jurors { juror: juror })
      juror-data
        (begin
          (map-set jurors { juror: juror }
            (merge juror-data { is-active: true })
          )
          (ok true)
        )
      ERR-JUROR-NOT-FOUND
    )
  )
)

;; ============================================================
;; CASE MANAGEMENT
;; ============================================================

;; Admin: create a new legal case and open it for jury assembly
(define-public (create-case
  (title       (string-ascii 100))
  (description (string-ascii 500))
  (plaintiff   principal)
  (defendant   principal)
  (judge       principal)
)
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (let ((new-case-id (next-case-id)))
      (map-set cases
        { case-id: new-case-id }
        {
          title:       title,
          description: description,
          plaintiff:   plaintiff,
          defendant:   defendant,
          judge:       judge,
          status:      STATUS-OPEN,
          created-at:  stacks-block-height,
          updated-at:  stacks-block-height,
          juror-count: u0
        }
      )
      (map-set case-proceedings-count { case-id: new-case-id } { count: u0 })
      (ok new-case-id)
    )
  )
)

;; Judge: add an active juror to the case's jury panel
(define-public (add-juror-to-panel (case-id uint) (juror principal))
  (let (
    (case-data  (unwrap! (map-get? cases  { case-id: case-id })   ERR-CASE-NOT-FOUND))
    (juror-data (unwrap! (map-get? jurors { juror:   juror   })   ERR-JUROR-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get judge case-data))          ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status case-data) STATUS-OPEN)       ERR-INVALID-STATUS)
    (asserts! (get is-active juror-data)                        ERR-JUROR-NOT-ACTIVE)
    (asserts! (not (is-juror-on-panel case-id juror))           ERR-JUROR-ALREADY-ON-PANEL)
    (asserts! (< (get juror-count case-data) MAX-JURORS)        ERR-PANEL-FULL)

    (let ((idx (get juror-count case-data)))
      (map-set jury-panels
        { case-id: case-id, juror: juror }
        { added-at: stacks-block-height, has-voted: false, vote: u0 }
      )
      (map-set panel-jurors
        { case-id: case-id, index: idx }
        { juror: juror }
      )
      (map-set cases { case-id: case-id }
        (merge case-data { juror-count: (+ idx u1), updated-at: stacks-block-height })
      )
      (map-set juror-current-case { juror: juror } { case-id: case-id })
      (ok true)
    )
  )
)

;; Judge: officially seat the jury (requires MIN-JURORS) and advance to jury-selected
(define-public (seat-jury (case-id uint))
  (let ((case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-CASE-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get judge case-data))        ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status case-data) STATUS-OPEN)     ERR-INVALID-STATUS)
    (asserts! (>= (get juror-count case-data) MIN-JURORS)    ERR-INSUFFICIENT-JURY)
    (map-set cases { case-id: case-id }
      (merge case-data { status: STATUS-JURY-SELECTED, updated-at: stacks-block-height })
    )
    (ok true)
  )
)

;; Judge: open deliberation phase
(define-public (begin-deliberation (case-id uint))
  (let ((case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-CASE-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get judge case-data))                ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status case-data) STATUS-JURY-SELECTED)    ERR-INVALID-STATUS)
    (map-set cases { case-id: case-id }
      (merge case-data { status: STATUS-DELIBERATING, updated-at: stacks-block-height })
    )
    (ok true)
  )
)

;; ============================================================
;; JURY VOTING
;; ============================================================

;; Juror: cast a secret vote during deliberation (1 = guilty, 2 = not-guilty)
(define-public (cast-vote (case-id uint) (vote uint))
  (let (
    (case-data    (unwrap! (map-get? cases       { case-id: case-id, })                           ERR-CASE-NOT-FOUND))
    (panel-entry  (unwrap! (map-get? jury-panels { case-id: case-id, juror: tx-sender })          ERR-JUROR-NOT-ON-PANEL))
  )
    (asserts! (is-eq (get status case-data) STATUS-DELIBERATING)         ERR-INVALID-STATUS)
    (asserts! (not (get has-voted panel-entry))                           ERR-ALREADY-VOTED)
    (asserts! (or (is-eq vote VERDICT-GUILTY) (is-eq vote VERDICT-NOT-GUILTY)) ERR-INVALID-STATUS)

    (map-set jury-panels
      { case-id: case-id, juror: tx-sender }
      (merge panel-entry { has-voted: true, vote: vote })
    )
    (ok true)
  )
)

;; ============================================================
;; VERDICT RECORDING  (immutable - stored once with map-insert)
;; ============================================================

;; Judge: record the final verdict; cannot be overwritten after this call
(define-public (record-verdict
  (case-id          uint)
  (verdict          uint)
  (guilty-votes     uint)
  (not-guilty-votes uint)
  (notes            (string-ascii 500))
)
  (let ((case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-CASE-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get judge case-data))              ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status case-data) STATUS-DELIBERATING)   ERR-INVALID-STATUS)
    (asserts! (is-none (map-get? verdicts { case-id: case-id }))   ERR-VERDICT-ALREADY-RECORDED)
    (asserts! (and (>= verdict u1) (<= verdict u4))                ERR-INVALID-STATUS)

    ;; map-insert guarantees a single, permanent write - subsequent calls are rejected
    (map-insert verdicts
      { case-id: case-id }
      {
        verdict:           verdict,
        guilty-votes:      guilty-votes,
        not-guilty-votes:  not-guilty-votes,
        recorded-at:       stacks-block-height,
        recorded-by:       tx-sender,
        notes:             notes
      }
    )
    (map-set cases { case-id: case-id }
      (merge case-data { status: STATUS-VERDICT-RENDERED, updated-at: stacks-block-height })
    )
    (ok true)
  )
)

;; Judge: close a case after verdict has been rendered
(define-public (close-case (case-id uint))
  (let ((case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-CASE-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get judge case-data))                   ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status case-data) STATUS-VERDICT-RENDERED)    ERR-INVALID-STATUS)
    (map-set cases { case-id: case-id }
      (merge case-data { status: STATUS-CLOSED, updated-at: stacks-block-height })
    )
    (ok true)
  )
)

;; ============================================================
;; LEGAL PROCEEDING DOCUMENTATION  (immutable - stored once via map-insert)
;; ============================================================

;; Submit a proceeding document identified by its off-chain hash;
;; accessible to judge, plaintiff, defendant, or admin while case is open
(define-public (submit-proceeding
  (case-id         uint)
  (proceeding-type (string-ascii 50))
  (title           (string-ascii 100))
  (document-hash   (buff 32))
)
  (let (
    (case-data  (unwrap! (map-get? cases                   { case-id: case-id }) ERR-CASE-NOT-FOUND))
    (proc-count (unwrap! (map-get? case-proceedings-count  { case-id: case-id }) ERR-CASE-NOT-FOUND))
  )
    (asserts!
      (or
        (is-eq tx-sender (get judge     case-data))
        (is-eq tx-sender (get plaintiff case-data))
        (is-eq tx-sender (get defendant case-data))
        (is-contract-owner)
      )
      ERR-NOT-AUTHORIZED
    )
    (asserts! (not (is-eq (get status case-data) STATUS-CLOSED)) ERR-CASE-CLOSED)

    (let ((new-proceeding-id (next-proceeding-id)))
      ;; Permanent record - map-insert prevents mutation
      (map-insert proceedings
        { proceeding-id: new-proceeding-id }
        {
          case-id:         case-id,
          proceeding-type: proceeding-type,
          title:           title,
          document-hash:   document-hash,
          submitted-by:    tx-sender,
          submitted-at:    stacks-block-height,
          is-sealed:       false
        }
      )
      (map-set case-proceedings-count { case-id: case-id }
        { count: (+ (get count proc-count) u1) }
      )
      (ok new-proceeding-id)
    )
  )
)

;; Judge: seal a proceeding to mark it as part of the official record
(define-public (seal-proceeding (proceeding-id uint))
  (let (
    (proc-data (unwrap! (map-get? proceedings { proceeding-id: proceeding-id }) ERR-PROCEEDING-NOT-FOUND))
    (case-data (unwrap! (map-get? cases        { case-id: (get case-id proc-data) })  ERR-CASE-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get judge case-data)) ERR-NOT-AUTHORIZED)
    (map-set proceedings
      { proceeding-id: proceeding-id }
      (merge proc-data { is-sealed: true })
    )
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Retrieve full case details
(define-read-only (get-case (case-id uint))
  (map-get? cases { case-id: case-id })
)

;; Retrieve juror profile
(define-read-only (get-juror (juror principal))
  (map-get? jurors { juror: juror })
)

;; Retrieve a juror's panel record for a case (includes vote status)
(define-read-only (get-panel-member (case-id uint) (juror principal))
  (map-get? jury-panels { case-id: case-id, juror: juror })
)

;; Retrieve juror at a specific panel index
(define-read-only (get-panel-juror-at-index (case-id uint) (index uint))
  (map-get? panel-jurors { case-id: case-id, index: index })
)

;; Retrieve the immutable verdict record for a case
(define-read-only (get-verdict (case-id uint))
  (map-get? verdicts { case-id: case-id })
)

;; Check whether a verdict has been recorded for a case
(define-read-only (has-verdict (case-id uint))
  (is-some (map-get? verdicts { case-id: case-id }))
)

;; Retrieve a specific proceeding document record
(define-read-only (get-proceeding (proceeding-id uint))
  (map-get? proceedings { proceeding-id: proceeding-id })
)

;; Retrieve number of proceedings filed for a case
(define-read-only (get-case-proceedings-count (case-id uint))
  (map-get? case-proceedings-count { case-id: case-id })
)

;; Check whether a juror is a member of a case panel
(define-read-only (is-on-panel (case-id uint) (juror principal))
  (is-juror-on-panel case-id juror)
)

;; Retrieve the active case assignment of a juror
(define-read-only (get-juror-current-case (juror principal))
  (map-get? juror-current-case { juror: juror })
)

;; Total number of cases created
(define-read-only (get-case-count)
  (var-get case-id-counter)
)

;; Total number of proceedings recorded
(define-read-only (get-proceeding-count)
  (var-get proceeding-id-counter)
)

;; Contract deployer / court administrator
(define-read-only (get-contract-owner)
  CONTRACT-OWNER
)
