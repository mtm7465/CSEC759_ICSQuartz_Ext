/// Decide whether consecutive unchanged-state executions
/// have exhausted the depth-aware retention allowance.
///
/// The first stale execution has stale_streak == 1.
/// A threshold of 2 therefore retains one stale execution
/// and resets on the second.
pub fn should_reset(
    stale_streak: usize,
    scan_depth: usize,
    depth_step: usize,
    max_patience: usize,
) -> bool {
    assert!(depth_step > 0, "depth_step must be positive");
    assert!(max_patience >= 2, "max_patience must be >= 2");

    let patience = 2usize
        .saturating_add(scan_depth / depth_step)
        .min(max_patience);

    stale_streak >= patience
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn shallow_state_is_retained_once() {
        assert!(!should_reset(1, 0, 4, 4));
        assert!(should_reset(2, 0, 4, 4));
    }

    #[test]
    fn deeper_state_has_more_patience() {
        assert!(!should_reset(2, 4, 4, 4));
        assert!(should_reset(3, 4, 4, 4));
    }

    #[test]
    fn patience_is_bounded() {
        assert!(!should_reset(3, 20, 4, 4));
        assert!(should_reset(4, 20, 4, 4));
    }

    #[test]
    fn same_streak_can_have_different_decisions() {
        assert!(should_reset(2, 0, 4, 4));
        assert!(!should_reset(2, 4, 4, 4));
    }
}
