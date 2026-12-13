const localOfflineReview = String.fromEnvironment(
  'LOCAL_OFFLINE_REVIEW',
  defaultValue: 'false',
) == 'true';
