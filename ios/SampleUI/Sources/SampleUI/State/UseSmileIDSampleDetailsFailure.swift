import Foundation

/// What verification details states: a stored job's `error` or `block`, or with no job the failed run that landed here.
public func useSmileIDSampleDetailsFailure(
  job: UseSmileIDSampleJob?,
  landedRun: UseSmileIDSampleErrorResolution?
) -> UseSmileIDSampleErrorResolution? {
  guard let job else { return landedRun }
  // The status endpoint returns no reason yet, so every such job resolves as the fallback.
  return job.status == .error || job.status == .blocked ? UseSmileIDSampleErrorHandling.forReason(nil) : nil
}

/// What a run that landed with no job states: its row, or that it stopped early when no row explains the failure.
public func useSmileIDSampleLandedFailure(
  status: UseSmileIDSampleFlowStatus,
  row: UseSmileIDSampleErrorResolution?
) -> UseSmileIDSampleErrorResolution? {
  status == .failed ? row ?? UseSmileIDSampleErrorHandling.unexplained : nil
}

/// Which failure a banner names: warning for one trying again later can get past, error for one it can't.
public enum UseSmileIDSampleBannerTone: Sendable {
  case warning
  case error
}

public extension UseSmileIDSampleErrorResolution {
  /// Warning when trying again later can get past the failure, error when the row's own action is Close.
  var bannerTone: UseSmileIDSampleBannerTone {
    action == .exit ? .error : .warning
  }
}

public extension UseSmileIDSampleErrorMessage {
  /// The message in the app's language.
  var text: String {
    switch self {
    case .couldNotStart: UseSmileIDSampleStrings.errorCouldNotStart
    case .endedEarly: UseSmileIDSampleStrings.errorEndedEarly
    case .idNumberInvalid: UseSmileIDSampleStrings.errorIdNumberInvalid
    case .phoneInvalid: UseSmileIDSampleStrings.errorPhoneInvalid
    case .emailInvalid: UseSmileIDSampleStrings.errorEmailInvalid
    case .contactRequired: UseSmileIDSampleStrings.errorContactRequired
    case .serviceNotSetUp: UseSmileIDSampleStrings.errorServiceNotSetUp
    case .sessionExpired: UseSmileIDSampleStrings.errorSessionExpired
    case .serviceUnavailable: UseSmileIDSampleStrings.errorServiceUnavailable
    case .notAvailable: UseSmileIDSampleStrings.errorNotAvailable
    case .updateApp: UseSmileIDSampleStrings.errorUpdateApp
    case .notFound: UseSmileIDSampleStrings.errorNotFound
    case .alreadyStarted: UseSmileIDSampleStrings.errorAlreadyStarted
    case .linkExpired: UseSmileIDSampleStrings.errorLinkExpired
    case .photosTooLarge: UseSmileIDSampleStrings.errorPhotosTooLarge
    case .tooManyAttempts: UseSmileIDSampleStrings.errorTooManyAttempts
    case .server: UseSmileIDSampleStrings.errorServer
    case .noConnection: UseSmileIDSampleStrings.errorNoConnection
    case .timeout: UseSmileIDSampleStrings.errorTimeout
    case .photoUnusable: UseSmileIDSampleStrings.errorPhotoUnusable
    case .photoRejected: UseSmileIDSampleStrings.errorPhotoRejected
    case .documentNotRecognised: UseSmileIDSampleStrings.errorDocumentNotRecognised
    case .faceCheckUnavailable: UseSmileIDSampleStrings.errorFaceCheckUnavailable
    case .noSavedSelfie: UseSmileIDSampleStrings.errorNoSavedSelfie
    case .idNumberNotAccepted: UseSmileIDSampleStrings.errorIdNumberNotAccepted
    case .idServiceDown: UseSmileIDSampleStrings.errorIdServiceDown
    case .couldNotFinish: UseSmileIDSampleStrings.errorCouldNotFinish
    case .notVerified: UseSmileIDSampleStrings.errorNotVerified
    }
  }
}
