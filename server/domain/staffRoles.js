export function isStaff(user) {
  return user?.role === 'employee' || user?.role === 'warden';
}