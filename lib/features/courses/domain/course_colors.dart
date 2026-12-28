/// Suggested colours from the approved course form prototype.
///
/// Course colours remain user-chosen `#RRGGBB` values; this list only defines
/// the swatches offered by the current form.
const courseColorOptions = <CourseColorOption>[
  CourseColorOption('Indigo', '#635BDB'),
  CourseColorOption('Ocean', '#0369A1'),
  CourseColorOption('Rust', '#C2410C'),
  CourseColorOption('Forest', '#047857'),
  CourseColorOption('Berry', '#BE185D'),
  CourseColorOption('Violet', '#7C3AED'),
  CourseColorOption('Amber', '#B45309'),
  CourseColorOption('Slate', '#475569'),
];

final courseColorPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

final class CourseColorOption {
  const CourseColorOption(this.label, this.hex);

  final String label;
  final String hex;
}
