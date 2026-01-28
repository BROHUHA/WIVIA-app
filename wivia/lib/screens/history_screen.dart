import 'package:flutter/material.dart';
import '../theme/wivia_theme.dart';
import '../widgets/glass_card.dart';
import '../services/history_service.dart';

/// History Screen showing past transfers - DYNAMIC from storage
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<TransferRecord> _transfers = [];
  String _filter = 'All'; // All, Sent, Received
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    
    List<TransferRecord> records;
    switch (_filter) {
      case 'Sent':
        records = await HistoryService.getSent();
        break;
      case 'Received':
        records = await HistoryService.getReceived();
        break;
      default:
        records = await HistoryService.getHistory();
    }
    
    setState(() {
      _transfers = records;
      _isLoading = false;
    });
  }

  void _setFilter(String filter) {
    setState(() => _filter = filter);
    _loadHistory();
  }

  Future<void> _deleteRecord(int index) async {
    final transfer = _transfers[index];
    if (transfer.id != null) {
      await HistoryService.deleteRecord(transfer.id!);
      _loadHistory();
    }
  }

  Future<void> _clearHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: WiviaTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Clear History?', style: TextStyle(color: Colors.white)),
        content: Text(
          'This will delete all transfer records.',
          style: TextStyle(color: WiviaTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: WiviaTheme.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear', style: TextStyle(color: WiviaTheme.error)),
          ),
        ],
      ),
    );
    
    if (confirm == true) {
      await HistoryService.clearHistory();
      _loadHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            // Title with clear button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'History',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (_transfers.isNotEmpty)
                    IconButton(
                      icon: Icon(Icons.delete_outline, color: WiviaTheme.textMuted),
                      onPressed: _clearHistory,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Your recent transfers',
                style: TextStyle(
                  color: WiviaTheme.textSecondary,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(height: 24),
            
            // Filter tabs
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  _FilterChip(
                    label: 'All',
                    isSelected: _filter == 'All',
                    onTap: () => _setFilter('All'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Sent',
                    isSelected: _filter == 'Sent',
                    onTap: () => _setFilter('Sent'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Received',
                    isSelected: _filter == 'Received',
                    onTap: () => _setFilter('Received'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            
            // Transfer list
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: WiviaTheme.primary))
                  : _transfers.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          onRefresh: _loadHistory,
                          color: WiviaTheme.primary,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            itemCount: _transfers.length,
                            itemBuilder: (context, index) {
                              final transfer = _transfers[index];
                              return _buildTransferItem(transfer, index);
                            },
                          ),
                        ),
            ),
            const SizedBox(height: 80), // Space for nav bar
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.history_rounded,
            color: WiviaTheme.textMuted,
            size: 64,
          ),
          const SizedBox(height: 16),
          Text(
            'No transfers yet',
            style: TextStyle(
              color: WiviaTheme.textSecondary,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your transfer history will appear here',
            style: TextStyle(
              color: WiviaTheme.textMuted,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransferItem(TransferRecord transfer, int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Dismissible(
        key: Key('transfer_${transfer.id ?? transfer.timestamp.millisecondsSinceEpoch}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => _deleteRecord(index),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          decoration: BoxDecoration(
            color: WiviaTheme.error.withOpacity(0.2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            Icons.delete_rounded,
            color: WiviaTheme.error,
          ),
        ),
        child: GlassCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Icon
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (transfer.isSent
                          ? WiviaTheme.primary
                          : WiviaTheme.accent)
                      .withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  transfer.isSent
                      ? Icons.upload_rounded
                      : Icons.download_rounded,
                  color:
                      transfer.isSent ? WiviaTheme.primary : WiviaTheme.accent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              
              // Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transfer.fileName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.phone_android_rounded,
                          color: WiviaTheme.textMuted,
                          size: 12,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          transfer.deviceName,
                          style: TextStyle(
                            color: WiviaTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${transfer.sizeFormatted} • ${transfer.speedMBps.toStringAsFixed(1)} MB/s',
                          style: TextStyle(
                            color: WiviaTheme.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              
              // Time
              Text(
                transfer.timeAgo,
                style: TextStyle(
                  color: WiviaTheme.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? WiviaTheme.primary : WiviaTheme.glassTint,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? Colors.transparent : WiviaTheme.glassBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : WiviaTheme.textSecondary,
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
