String? githubSlug(String remote) {
  final match = RegExp(
    r'github\.com[:/]([^/\s:]+)/([^/\s]+?)(?:\.git)?/?$',
  ).firstMatch(remote.trim());
  if (match == null) return null;
  return '${match.group(1)}/${match.group(2)}';
}
