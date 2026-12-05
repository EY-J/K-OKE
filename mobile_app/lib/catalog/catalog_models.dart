import '../feasibility/youtube_video.dart';

/// Editorial song identity. Numbers belong to songs, never to YouTube uploads.
class CatalogSong {
  const CatalogSong({
    required this.id,
    required this.songNumber,
    required this.title,
    required this.artist,
    required this.language,
    required this.createdAt,
    this.retiredAt,
  });

  final String id;
  final int songNumber;
  final String title;
  final String artist;
  final String language;
  final DateTime createdAt;
  final DateTime? retiredAt;
}

class CatalogCategory {
  const CatalogCategory(this.code, this.label, this.displayOrder);

  final String code;
  final String label;
  final int displayOrder;
}

/// Private discovery record. Its presence is never an approval.
class DiscoveryCandidate {
  const DiscoveryCandidate({
    required this.videoId,
    required this.originalTitle,
    required this.description,
    required this.channelTitle,
    required this.discoveredAt,
    this.thumbnailUrl,
  });

  final String videoId;
  final String originalTitle;
  final String description;
  final String channelTitle;
  final String? thumbnailUrl;
  final DateTime discoveredAt;

  void validate() {
    if (!isValidYouTubeVideoId(videoId) ||
        originalTitle.trim().isEmpty ||
        channelTitle.trim().isEmpty) {
      throw ArgumentError('Candidate needs a valid YouTube ID and metadata');
    }
  }
}

enum KaraokeType { lyricsVideo, minusOne, instrumentalBacking }

enum CandidateReviewState { pending, approved, rejected, revoked }

enum VideoVerificationStatus { approved, revoked }

enum VerificationDecision { approved, rejected, revoked }

/// An explicit human review; all four checks are required for approval.
class ApprovalEvidence {
  const ApprovalEvidence({
    required this.reviewer,
    required this.reviewedAt,
    required this.notes,
    required this.karaokeContentConfirmed,
    required this.pictureConfirmed,
    required this.audioConfirmed,
    required this.embeddingConfirmed,
  });

  final String reviewer;
  final DateTime reviewedAt;
  final String notes;
  final bool karaokeContentConfirmed;
  final bool pictureConfirmed;
  final bool audioConfirmed;
  final bool embeddingConfirmed;

  void validate() {
    if (reviewer.trim().isEmpty ||
        notes.trim().isEmpty ||
        !karaokeContentConfirmed ||
        !pictureConfirmed ||
        !audioConfirmed ||
        !embeddingConfirmed) {
      throw ArgumentError(
        'Approval requires recorded human content and playback review',
      );
    }
  }
}

class KaraokeVideo {
  const KaraokeVideo({
    required this.videoId,
    required this.songId,
    required this.channelTitle,
    required this.originalTitle,
    required this.type,
    required this.status,
    required this.verifiedAt,
    required this.metadataCheckedAt,
    required this.available,
    this.thumbnailUrl,
  });

  final String videoId;
  final String songId;
  final String channelTitle;
  final String originalTitle;
  final String? thumbnailUrl;
  final KaraokeType type;
  final VideoVerificationStatus status;
  final DateTime verifiedAt;
  final DateTime metadataCheckedAt;
  final bool available;
}

class VerificationEvent {
  const VerificationEvent({
    required this.id,
    required this.videoId,
    required this.decision,
    required this.reviewer,
    required this.reviewedAt,
    required this.notes,
    required this.karaokeContentConfirmed,
    required this.pictureConfirmed,
    required this.audioConfirmed,
    required this.embeddingConfirmed,
    this.songId,
  });

  final int id;
  final String videoId;
  final String? songId;
  final VerificationDecision decision;
  final String reviewer;
  final DateTime reviewedAt;
  final String notes;
  final bool karaokeContentConfirmed;
  final bool pictureConfirmed;
  final bool audioConfirmed;
  final bool embeddingConfirmed;
}

/// Human-approved editorial entry. Automatically filtered live results use a
/// separate session-only type and do not inherit this approval status.
class ApprovedCatalogEntry {
  const ApprovedCatalogEntry({
    required this.songId,
    required this.songNumber,
    required this.title,
    required this.artist,
    required this.language,
    required this.videoId,
    required this.originalTitle,
    required this.channelTitle,
    required this.karaokeType,
    required this.verifiedAt,
    this.thumbnailUrl,
  });

  final String songId;
  final int songNumber;
  final String title;
  final String artist;
  final String language;
  final String videoId;
  final String originalTitle;
  final String channelTitle;
  final KaraokeType karaokeType;
  final DateTime verifiedAt;
  final String? thumbnailUrl;
}
