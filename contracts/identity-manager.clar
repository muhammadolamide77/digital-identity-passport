;; Digital Identity Passport Smart Contract - Identity Manager
;; Comprehensive self-sovereign identity management with privacy-preserving verification

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u1))
(define-constant ERR_IDENTITY_NOT_FOUND (err u2))
(define-constant ERR_CREDENTIAL_NOT_FOUND (err u3))
(define-constant ERR_GUARDIAN_NOT_FOUND (err u4))
(define-constant ERR_INVALID_VERIFICATION (err u5))
(define-constant ERR_IDENTITY_ALREADY_EXISTS (err u6))
(define-constant ERR_RECOVERY_NOT_INITIATED (err u7))
(define-constant ERR_INSUFFICIENT_GUARDIANS (err u8))
(define-constant ERR_CREDENTIAL_REVOKED (err u9))
(define-constant ERR_INVALID_PROOF (err u10))

;; Data Variables
(define-data-var next-identity-id uint u1)
(define-data-var next-credential-id uint u1)
(define-data-var next-verification-id uint u1)
(define-data-var minimum-guardian-approvals uint u2)
(define-data-var identity-recovery-timeout uint u604800) ;; 7 days in seconds
(define-data-var platform-reputation-weight uint u100)

;; Data Maps
(define-map DigitalIdentities
  { identity-id: uint }
  {
    owner: principal,
    did-document: (string-ascii 256), ;; Decentralized Identifier Document
    creation-date: uint,
    last-updated: uint,
    verification-level: uint, ;; 1-5 (1=basic, 5=government-verified)
    reputation-score: uint, ;; 0-1000 reputation points
    status: (string-ascii 16), ;; active, suspended, revoked, recovery
    privacy-settings: (string-ascii 32), ;; public, private, selective
    backup-method: (string-ascii 32), ;; guardian, social, biometric, hybrid
    total-verifications: uint,
    successful-verifications: uint,
    identity-attributes: (list 10 (string-ascii 64))
  }
)

(define-map IdentityProfiles
  { identity-id: uint }
  {
    display-name: (string-ascii 64),
    bio: (string-ascii 256),
    avatar-hash: (string-ascii 64),
    location: (string-ascii 64), ;; Optional, privacy-controlled
    website: (string-ascii 128),
    professional-title: (string-ascii 128),
    organization: (string-ascii 128),
    contact-methods: (list 3 (string-ascii 128)),
    social-links: (list 5 (string-ascii 128)),
    skills-tags: (list 10 (string-ascii 32)),
    languages: (list 5 (string-ascii 16)),
    timezone: (string-ascii 16)
  }
)

(define-map VerifiableCredentials
  { credential-id: uint }
  {
    identity-id: uint,
    issuer: principal,
    credential-type: (string-ascii 64), ;; education, professional, government, skill
    credential-name: (string-ascii 128),
    issuer-name: (string-ascii 128),
    issue-date: uint,
    expiry-date: uint,
    verification-method: (string-ascii 32), ;; digital-signature, biometric, multi-factor
    credential-data-hash: (string-ascii 64), ;; Hash of credential data for verification
    revocation-registry: (string-ascii 64),
    status: (string-ascii 16), ;; active, expired, revoked, suspended
    verification-proofs: (list 5 (string-ascii 128)),
    endorsements: uint, ;; Number of third-party endorsements
    usage-count: uint ;; Number of times credential was used for verification
  }
)

(define-map IdentityGuardians
  { identity-id: uint, guardian: principal }
  {
    guardian-type: (string-ascii 32), ;; family, friend, professional, institutional
    relationship: (string-ascii 64),
    authorization-date: uint,
    guardian-status: (string-ascii 16), ;; active, inactive, pending
    recovery-weight: uint, ;; 1-10 weight in recovery decisions
    contact-info: (string-ascii 128),
    backup-contact: (string-ascii 128),
    verification-method: (string-ascii 32),
    last-activity: uint,
    total-recoveries-assisted: uint
  }
)

(define-map IdentityRecovery
  { identity-id: uint }
  {
    recovery-initiator: principal,
    initiation-date: uint,
    recovery-status: (string-ascii 16), ;; initiated, pending, approved, completed, rejected
    required-approvals: uint,
    current-approvals: uint,
    approving-guardians: (list 10 principal),
    new-owner-candidate: principal,
    recovery-evidence: (string-ascii 256),
    expiry-date: uint,
    recovery-method: (string-ascii 32) ;; guardian-consensus, social-recovery, legal-process
  }
)

(define-map VerificationRequests
  { verification-id: uint }
  {
    identity-id: uint,
    verifier: principal,
    verification-type: (string-ascii 32), ;; age, identity, credential, reputation
    requested-attributes: (list 5 (string-ascii 64)),
    request-date: uint,
    response-deadline: uint,
    verification-status: (string-ascii 16), ;; pending, approved, denied, expired
    privacy-level: (string-ascii 16), ;; full-disclosure, selective, zero-knowledge
    verification-purpose: (string-ascii 128),
    data-retention-period: uint,
    compliance-requirements: (list 3 (string-ascii 64))
  }
)

(define-map IdentityEndorsements
  { identity-id: uint, endorser: principal }
  {
    endorsement-type: (string-ascii 32), ;; skill, character, professional, personal
    endorsement-category: (string-ascii 64),
    endorsement-text: (string-ascii 256),
    endorsement-date: uint,
    endorsement-weight: uint, ;; 1-5 based on endorser reputation
    verification-status: (string-ascii 16), ;; verified, pending, disputed
    relationship-type: (string-ascii 32),
    endorsement-context: (string-ascii 128),
    public-visibility: bool
  }
)

(define-map PrivacyPreferences
  { identity-id: uint }
  {
    data-sharing-level: (string-ascii 16), ;; minimal, standard, comprehensive
    attribute-visibility: (list 10 (string-ascii 32)), ;; List of visible attributes
    verification-auto-approval: bool,
    guardian-visibility: bool,
    credential-public-listing: bool,
    endorsement-visibility: bool,
    reputation-public: bool,
    contact-info-sharing: (string-ascii 16), ;; none, verified-only, public
    data-retention-preferences: uint, ;; Days to retain shared data
    anonymous-interaction-allowed: bool
  }
)

;; Private Functions
(define-private (is-identity-owner (identity-id uint) (caller principal))
  (match (map-get? DigitalIdentities { identity-id: identity-id })
    identity-data (is-eq (get owner identity-data) caller)
    false
  )
)

(define-private (is-authorized-guardian (identity-id uint) (guardian principal))
  (match (map-get? IdentityGuardians { identity-id: identity-id, guardian: guardian })
    guardian-data (is-eq (get guardian-status guardian-data) "active")
    false
  )
)

(define-private (calculate-reputation-score (verifications uint) (successful uint) (endorsements uint))
  (let (
    (success-rate (if (> verifications u0) (/ (* successful u100) verifications) u100))
    (verification-points (* success-rate u5))
    (endorsement-points (* endorsements u10))
  )
    (+ verification-points endorsement-points)
  )
)

(define-private (is-credential-valid (credential-id uint))
  (match (map-get? VerifiableCredentials { credential-id: credential-id })
    credential-data
      (and
        (is-eq (get status credential-data) "active")
        (> (get expiry-date credential-data) (unwrap-panic (get-block-info? time (- block-height u1))))
      )
    false
  )
)

(define-private (update-reputation-score (identity-id uint))
  (let (
    (identity-data (unwrap-panic (map-get? DigitalIdentities { identity-id: identity-id })))
    (total-verifications (get total-verifications identity-data))
    (successful-verifications (get successful-verifications identity-data))
    (endorsement-count u0) ;; Simplified for this implementation
    (new-score (calculate-reputation-score total-verifications successful-verifications endorsement-count))
  )
    (map-set DigitalIdentities
      { identity-id: identity-id }
      (merge identity-data { reputation-score: new-score })
    )
  )
)

;; Public Functions

;; Create Digital Identity
(define-public (create-identity
  (did-document (string-ascii 256))
  (display-name (string-ascii 64))
  (verification-level uint)
  (privacy-settings (string-ascii 32))
  (backup-method (string-ascii 32))
)
  (let (
    (identity-id (var-get next-identity-id))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (asserts! (and (>= verification-level u1) (<= verification-level u5)) ERR_INVALID_VERIFICATION)
    (asserts! (> (len display-name) u0) ERR_INVALID_VERIFICATION)
    
    ;; Create main identity record
    (map-set DigitalIdentities
      { identity-id: identity-id }
      {
        owner: tx-sender,
        did-document: did-document,
        creation-date: current-time,
        last-updated: current-time,
        verification-level: verification-level,
        reputation-score: u100, ;; Starting reputation
        status: "active",
        privacy-settings: privacy-settings,
        backup-method: backup-method,
        total-verifications: u0,
        successful-verifications: u0,
        identity-attributes: (list)
      }
    )
    
    ;; Create identity profile
    (map-set IdentityProfiles
      { identity-id: identity-id }
      {
        display-name: display-name,
        bio: "",
        avatar-hash: "",
        location: "",
        website: "",
        professional-title: "",
        organization: "",
        contact-methods: (list),
        social-links: (list),
        skills-tags: (list),
        languages: (list),
        timezone: "UTC"
      }
    )
    
    ;; Set default privacy preferences
    (map-set PrivacyPreferences
      { identity-id: identity-id }
      {
        data-sharing-level: "standard",
        attribute-visibility: (list),
        verification-auto-approval: false,
        guardian-visibility: true,
        credential-public-listing: false,
        endorsement-visibility: true,
        reputation-public: true,
        contact-info-sharing: "verified-only",
        data-retention-preferences: u30, ;; 30 days default
        anonymous-interaction-allowed: true
      }
    )
    
    (var-set next-identity-id (+ identity-id u1))
    (ok identity-id)
  )
)

;; Issue Verifiable Credential
(define-public (issue-credential
  (identity-id uint)
  (credential-type (string-ascii 64))
  (credential-name (string-ascii 128))
  (issuer-name (string-ascii 128))
  (expiry-date uint)
  (credential-data-hash (string-ascii 64))
  (verification-method (string-ascii 32))
)
  (let (
    (credential-id (var-get next-credential-id))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (identity-data (unwrap! (map-get? DigitalIdentities { identity-id: identity-id }) ERR_IDENTITY_NOT_FOUND))
  )
    (asserts! (> expiry-date current-time) ERR_INVALID_VERIFICATION)
    (asserts! (> (len credential-name) u0) ERR_INVALID_VERIFICATION)
    
    (map-set VerifiableCredentials
      { credential-id: credential-id }
      {
        identity-id: identity-id,
        issuer: tx-sender,
        credential-type: credential-type,
        credential-name: credential-name,
        issuer-name: issuer-name,
        issue-date: current-time,
        expiry-date: expiry-date,
        verification-method: verification-method,
        credential-data-hash: credential-data-hash,
        revocation-registry: "",
        status: "active",
        verification-proofs: (list),
        endorsements: u0,
        usage-count: u0
      }
    )
    
    (var-set next-credential-id (+ credential-id u1))
    (ok credential-id)
  )
)

;; Add Identity Guardian
(define-public (add-guardian
  (identity-id uint)
  (guardian principal)
  (guardian-type (string-ascii 32))
  (relationship (string-ascii 64))
  (recovery-weight uint)
  (contact-info (string-ascii 128))
)
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (asserts! (is-identity-owner identity-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (and (>= recovery-weight u1) (<= recovery-weight u10)) ERR_INVALID_VERIFICATION)
    
    (map-set IdentityGuardians
      { identity-id: identity-id, guardian: guardian }
      {
        guardian-type: guardian-type,
        relationship: relationship,
        authorization-date: current-time,
        guardian-status: "active",
        recovery-weight: recovery-weight,
        contact-info: contact-info,
        backup-contact: "",
        verification-method: "digital-signature",
        last-activity: current-time,
        total-recoveries-assisted: u0
      }
    )
    (ok true)
  )
)

;; Initiate Identity Recovery
(define-public (initiate-recovery
  (identity-id uint)
  (new-owner-candidate principal)
  (recovery-evidence (string-ascii 256))
)
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (recovery-timeout (var-get identity-recovery-timeout))
  )
    (asserts! (is-authorized-guardian identity-id tx-sender) ERR_UNAUTHORIZED)
    
    (map-set IdentityRecovery
      { identity-id: identity-id }
      {
        recovery-initiator: tx-sender,
        initiation-date: current-time,
        recovery-status: "initiated",
        required-approvals: (var-get minimum-guardian-approvals),
        current-approvals: u0,
        approving-guardians: (list),
        new-owner-candidate: new-owner-candidate,
        recovery-evidence: recovery-evidence,
        expiry-date: (+ current-time recovery-timeout),
        recovery-method: "guardian-consensus"
      }
    )
    
    ;; Update identity status to recovery mode
    (let (
      (identity-data (unwrap-panic (map-get? DigitalIdentities { identity-id: identity-id })))
    )
      (map-set DigitalIdentities
        { identity-id: identity-id }
        (merge identity-data { status: "recovery" })
      )
    )
    (ok true)
  )
)

;; Verify Identity Credential
(define-public (verify-credential
  (credential-id uint)
  (verification-context (string-ascii 128))
)
  (let (
    (credential-data (unwrap! (map-get? VerifiableCredentials { credential-id: credential-id }) ERR_CREDENTIAL_NOT_FOUND))
    (identity-id (get identity-id credential-data))
  )
    (asserts! (is-credential-valid credential-id) ERR_CREDENTIAL_REVOKED)
    
    ;; Update credential usage count
    (map-set VerifiableCredentials
      { credential-id: credential-id }
      (merge credential-data {
        usage-count: (+ (get usage-count credential-data) u1)
      })
    )
    
    ;; Update identity verification statistics
    (let (
      (identity-data (unwrap-panic (map-get? DigitalIdentities { identity-id: identity-id })))
    )
      (map-set DigitalIdentities
        { identity-id: identity-id }
        (merge identity-data {
          total-verifications: (+ (get total-verifications identity-data) u1),
          successful-verifications: (+ (get successful-verifications identity-data) u1),
          last-updated: (unwrap-panic (get-block-info? time (- block-height u1)))
        })
      )
    )
    
    ;; Update reputation score
    (update-reputation-score identity-id)
    (ok true)
  )
)

;; Add Identity Endorsement
(define-public (endorse-identity
  (identity-id uint)
  (endorsement-type (string-ascii 32))
  (endorsement-category (string-ascii 64))
  (endorsement-text (string-ascii 256))
  (relationship-type (string-ascii 32))
)
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (identity-data (unwrap! (map-get? DigitalIdentities { identity-id: identity-id }) ERR_IDENTITY_NOT_FOUND))
  )
    (asserts! (not (is-eq tx-sender (get owner identity-data))) ERR_UNAUTHORIZED) ;; Cannot endorse self
    
    (map-set IdentityEndorsements
      { identity-id: identity-id, endorser: tx-sender }
      {
        endorsement-type: endorsement-type,
        endorsement-category: endorsement-category,
        endorsement-text: endorsement-text,
        endorsement-date: current-time,
        endorsement-weight: u3, ;; Default weight
        verification-status: "verified",
        relationship-type: relationship-type,
        endorsement-context: "",
        public-visibility: true
      }
    )
    (ok true)
  )
)

;; Update Privacy Preferences
(define-public (update-privacy-settings
  (identity-id uint)
  (data-sharing-level (string-ascii 16))
  (verification-auto-approval bool)
  (reputation-public bool)
)
  (let (
    (privacy-data (unwrap! (map-get? PrivacyPreferences { identity-id: identity-id }) ERR_IDENTITY_NOT_FOUND))
  )
    (asserts! (is-identity-owner identity-id tx-sender) ERR_UNAUTHORIZED)
    
    (map-set PrivacyPreferences
      { identity-id: identity-id }
      (merge privacy-data {
        data-sharing-level: data-sharing-level,
        verification-auto-approval: verification-auto-approval,
        reputation-public: reputation-public
      })
    )
    (ok true)
  )
)

;; Revoke Credential
(define-public (revoke-credential (credential-id uint))
  (let (
    (credential-data (unwrap! (map-get? VerifiableCredentials { credential-id: credential-id }) ERR_CREDENTIAL_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get issuer credential-data)) ERR_UNAUTHORIZED)
    
    (map-set VerifiableCredentials
      { credential-id: credential-id }
      (merge credential-data { status: "revoked" })
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get Identity Information
(define-read-only (get-identity (identity-id uint))
  (map-get? DigitalIdentities { identity-id: identity-id })
)

;; Get Identity Profile
(define-read-only (get-identity-profile (identity-id uint))
  (map-get? IdentityProfiles { identity-id: identity-id })
)

;; Get Credential Information
(define-read-only (get-credential (credential-id uint))
  (map-get? VerifiableCredentials { credential-id: credential-id })
)

;; Get Guardian Information
(define-read-only (get-guardian-info (identity-id uint) (guardian principal))
  (map-get? IdentityGuardians { identity-id: identity-id, guardian: guardian })
)

;; Get Recovery Status
(define-read-only (get-recovery-status (identity-id uint))
  (map-get? IdentityRecovery { identity-id: identity-id })
)

;; Get Privacy Preferences
(define-read-only (get-privacy-preferences (identity-id uint))
  (map-get? PrivacyPreferences { identity-id: identity-id })
)

;; Get Endorsement
(define-read-only (get-endorsement (identity-id uint) (endorser principal))
  (map-get? IdentityEndorsements { identity-id: identity-id, endorser: endorser })
)

;; Get Identity Count
(define-read-only (get-identity-count)
  (- (var-get next-identity-id) u1)
)

;; Get Credential Count
(define-read-only (get-credential-count)
  (- (var-get next-credential-id) u1)
)

;; Check Identity Ownership
(define-read-only (check-identity-ownership (identity-id uint) (caller principal))
  (is-identity-owner identity-id caller)
)

;; Validate Credential Status
(define-read-only (validate-credential (credential-id uint))
  (is-credential-valid credential-id)
)


;; title: identity-manager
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

