import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_app/models/user.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/search_field.dart';

/// Username search: a [SearchField] that calls [onSearch] once typing pauses
/// with at least [minQueryLength] letters, then shows the hint, loading, error
/// (with retry), empty state or one [resultBuilder] row per user.
///
/// By default the results fill the remaining height and scroll (Find people).
/// Set [shrinkWrap] to `true` inside a scrolling screen (admin forms).
class UserSearchField extends StatefulWidget {
  const UserSearchField({
    super.key,
    required this.onSearch,
    required this.resultBuilder,
    this.shrinkWrap = false,
  });

  static const int minQueryLength = 2;

  final Future<List<User>> Function(String query) onSearch;
  final Widget Function(BuildContext context, User user) resultBuilder;
  final bool shrinkWrap;

  @override
  State<UserSearchField> createState() => _UserSearchFieldState();
}

class _UserSearchFieldState extends State<UserSearchField> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  List<User> _results = [];
  bool _isSearching = false;
  bool _failed = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// Waits for a pause in typing so one request is sent, not one per key.
  void _onChanged(String text) {
    _debounce?.cancel();
    final query = text.trim();
    if (query.length < UserSearchField.minQueryLength) {
      setState(() {
        _query = query;
        _results = [];
        _isSearching = false;
        _failed = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(query));
  }

  Future<void> _search(String query) async {
    setState(() {
      _query = query;
      _isSearching = true;
      _failed = false;
    });

    try {
      final results = await widget.onSearch(query);
      // Ignore a response that arrives after the user changed the query.
      if (!mounted || query != _query) return;
      setState(() {
        _results = results;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted || query != _query) return;
      setState(() {
        _failed = true;
        _isSearching = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final field = SearchField(
      controller: _controller,
      onChanged: _onChanged,
      hintText: 'Search by username',
    );
    if (widget.shrinkWrap) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [field, _buildResults()],
      );
    }
    return Column(
      children: [
        field,
        Expanded(child: _buildResults()),
      ],
    );
  }

  Widget _buildResults() {
    if (_query.length < UserSearchField.minQueryLength) {
      return _placeholder(
        const EmptyState(
          icon: Icons.person_search_outlined,
          title: 'Find people',
          subtitle: 'Type at least 2 letters of a username.',
        ),
      );
    }
    if (_isSearching) {
      return LoadingState(height: widget.shrinkWrap ? 120 : null);
    }
    if (_failed) {
      return _placeholder(
        ErrorState(
          message: 'Search is unavailable right now.',
          onRetry: () => _search(_query),
        ),
      );
    }
    if (_results.isEmpty) {
      return _placeholder(
        EmptyState(
          icon: Icons.person_off_outlined,
          title: 'No members match "$_query"',
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: widget.shrinkWrap,
      physics: widget.shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.symmetric(vertical: widget.shrinkWrap ? 12 : 20),
      itemCount: _results.length,
      itemBuilder: (context, index) =>
          widget.resultBuilder(context, _results[index]),
    );
  }

  /// Keeps a placeholder scrollable in the expanded layout, so pull to
  /// refresh still works around it.
  Widget _placeholder(Widget child) {
    if (widget.shrinkWrap) return child;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: constraints.maxWidth,
            minHeight: constraints.maxHeight,
          ),
          child: child,
        ),
      ),
    );
  }
}
